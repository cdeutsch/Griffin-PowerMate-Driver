//
//  StatusMenu.swift
//  Menu bar icon and menu.
//

import AppKit
import ApplicationServices
import ServiceManagement

final class StatusMenu: NSObject, NSMenuDelegate {
    private enum Key {
        static let useMediaKeys = "useMediaKeys"
        static let ledFollowsVolume = "ledFollowsVolume"
    }

    private let knob: Knob
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let connectionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let volumeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let mediaKeysItem = NSMenuItem(title: "Use Media Keys (Shows Volume HUD)", action: #selector(toggleMediaKeys), keyEquivalent: "")
    private let ledItem = NSMenuItem(title: "LED Follows Volume", action: #selector(toggleLED), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    init(knob: Knob) {
        self.knob = knob
        super.init()
        UserDefaults.standard.register(defaults: [Key.useMediaKeys: false, Key.ledFollowsVolume: true])
        knob.volume.useMediaKeys = UserDefaults.standard.bool(forKey: Key.useMediaKeys)
        knob.ledFollowsVolume = UserDefaults.standard.bool(forKey: Key.ledFollowsVolume)

        connectionItem.isEnabled = false
        volumeItem.isEnabled = false
        for entry in [mediaKeysItem, ledItem, loginItem] { entry.target = self }
        let about = NSMenuItem(title: "About PowerMate Volume", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        let quit = NSMenuItem(title: "Quit PowerMate Volume", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        for entry in [connectionItem, volumeItem, .separator(), mediaKeysItem, ledItem, loginItem, .separator(), about, quit] {
            menu.addItem(entry)
        }
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    /// Update the icon (and the menu, if open) from the current state.
    func refresh() {
        let muted = knob.volume.isMuted
        let symbol = muted ? "speaker.slash" : "speaker.wave.2"
        let description = knob.isConnected ? (muted ? "Muted" : "Volume") : "PowerMate not connected"
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
        item.button?.appearsDisabled = !knob.isConnected
        item.button?.toolTip = "PowerMate Volume: \(description)"
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        connectionItem.title = knob.isConnected ? "PowerMate connected" : "PowerMate not connected"
        let device = knob.volume.deviceName.map { " on \($0)" } ?? ""
        if knob.volume.isMuted {
            volumeItem.title = "Muted\(device)"
        } else if let level = knob.volume.level {
            volumeItem.title = "Volume \(Int((level * 100).rounded()))%\(device)"
        } else {
            volumeItem.title = "No adjustable output\(device)"
        }
        mediaKeysItem.state = knob.volume.useMediaKeys ? .on : .off
        if knob.volume.useMediaKeys && !AXIsProcessTrusted() {
            mediaKeysItem.title = "Use Media Keys (Needs Accessibility)"
        } else {
            mediaKeysItem.title = "Use Media Keys (Shows Volume HUD)"
        }
        ledItem.state = knob.ledFollowsVolume ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    // MARK: Actions

    @objc private func toggleMediaKeys() {
        let enable = !knob.volume.useMediaKeys
        if enable && !AXIsProcessTrusted() {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Allow Accessibility for media keys?"
            alert.informativeText = """
                To show the system volume display, PowerMate Volume sends the same volume and \
                mute key presses your keyboard does. macOS only delivers key presses from apps \
                you have allowed under Privacy & Security > Accessibility.

                The app sends only volume up, volume down and mute. It does not read your keyboard. \
                Until access is granted, the knob keeps working without the volume display.
                """
            alert.addButton(withTitle: "Continue")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            // Adds the app to the Accessibility list and shows the system prompt.
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        knob.volume.useMediaKeys = enable
        UserDefaults.standard.set(enable, forKey: Key.useMediaKeys)
        refresh()
    }

    @objc private func toggleLED() {
        knob.ledFollowsVolume.toggle()
        UserDefaults.standard.set(knob.ledFollowsVolume, forKey: Key.ledFollowsVolume)
        refresh()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        refresh()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let credits = NSAttributedString(
            string: "Turns a Griffin PowerMate into a volume knob.\n\nBased on Griffin-PowerMate-Driver by James Lockman (MIT License).",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
