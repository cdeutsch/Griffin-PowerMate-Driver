//
//  Volume.swift
//  Output volume and mute for the current default output device.
//
//  Two paths:
//  - Direct (default): CoreAudio calls. Needs no permission. No system volume HUD.
//  - Media keys (optional): posts the same events as the keyboard volume keys, so macOS
//    shows its HUD. Posting events needs Accessibility; without it we fall back to Direct.
//

import AppKit
import ApplicationServices
import CAudioVolume
import CoreAudio

final class Volume {
    /// Called on the main thread whenever volume, mute or the output device changes.
    var onChange: (() -> Void)?

    /// When set, adjustments use media key events instead of CoreAudio.
    var useMediaKeys = false

    private var device: AudioDeviceID = kAudioObjectUnknown
    /// Volume saved by our own mute on devices with no mute control (e.g. some HDMI outputs).
    private var softMute: (device: AudioDeviceID, volume: Float)?

    init() {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            self?.attachToDefaultDevice()
        }
        attachToDefaultDevice()
    }

    // MARK: State

    /// 0.0 to 1.0, or nil if there is no output device with a volume control.
    var level: Float? {
        let v = caudio_get_device_volume(device)
        return v < 0 ? nil : v
    }

    var isMuted: Bool {
        if let soft = softMute, soft.device == device { return true }
        var addr = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &addr) else { return false }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr && value != 0
    }

    var deviceName: String? {
        var addr = Self.address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    // MARK: Actions

    /// Change volume by `amount` (e.g. 0.01 = 1%). Turning the knob also unmutes, like the volume keys.
    func adjust(by amount: Float) {
        if useMediaKeys && AXIsProcessTrusted() {
            // Shift+Option volume keys move in quarter steps of 1/64 (about 1.6%).
            let presses = max(1, Int((abs(amount) * 64).rounded()))
            for _ in 0..<presses {
                MediaKey.post(amount > 0 ? MediaKey.soundUp : MediaKey.soundDown, fine: true)
            }
            return
        }
        if isMuted { setMuted(false) }
        guard let current = level else { return }
        caudio_set_device_volume(device, min(1, max(0, current + amount)))
        onChange?()
    }

    func toggleMute() {
        if useMediaKeys && AXIsProcessTrusted() {
            MediaKey.post(MediaKey.mute, fine: false)
            return
        }
        setMuted(!isMuted)
        onChange?()
    }

    // MARK: Private

    private func setMuted(_ muted: Bool) {
        // Undo any soft mute on whichever device it was applied to, even if the default has
        // changed since, so a level is never lost.
        if let soft = softMute {
            caudio_set_device_volume(soft.device, soft.volume)
            softMute = nil
            if !muted || soft.device == device { return }
        }
        var addr = Self.address(kAudioDevicePropertyMute)
        var settable: DarwinBoolean = false
        if AudioObjectHasProperty(device, &addr),
           AudioObjectIsPropertySettable(device, &addr, &settable) == noErr, settable.boolValue {
            var value: UInt32 = muted ? 1 : 0
            AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        } else if muted, let current = level {
            softMute = (device, current)
            caudio_set_device_volume(device, 0)
        }
    }

    /// Follow the default output device, and listen on it for volume/mute changes made elsewhere
    /// (keyboard keys, Control Center) so the menu and LED stay current.
    private func attachToDefaultDevice() {
        var id = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        if id != device {
            if device != kAudioObjectUnknown { listen(on: device, add: false) }
            device = id
            if device != kAudioObjectUnknown { listen(on: device, add: true) }
        }
        onChange?()
    }

    private lazy var deviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.onChange?()
    }

    private func listen(on id: AudioDeviceID, add: Bool) {
        for selector in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute] {
            var addr = Self.address(selector, element: kAudioObjectPropertyElementWildcard)
            if add {
                AudioObjectAddPropertyListenerBlock(id, &addr, .main, deviceListener)
            } else {
                AudioObjectRemovePropertyListenerBlock(id, &addr, .main, deviceListener)
            }
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
                                element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }
}

/// System-defined media key events: the same events the keyboard's volume keys send.
enum MediaKey {
    static let soundUp: Int32 = 0    // NX_KEYTYPE_SOUND_UP
    static let soundDown: Int32 = 1  // NX_KEYTYPE_SOUND_DOWN
    static let mute: Int32 = 7       // NX_KEYTYPE_MUTE

    static func post(_ key: Int32, fine: Bool) {
        let modifiers: NSEvent.ModifierFlags = fine ? [.shift, .option] : []
        for down in [true, false] {
            let state = down ? 0xa00 : 0xb00
            let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: modifiers.rawValue | UInt(state)),
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                subtype: 8, data1: Int(key) << 16 | state, data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
