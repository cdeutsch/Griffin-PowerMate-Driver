//
//  Knob.swift
//  Connects the PowerMate to the volume: turn to change it, press to mute.
//

import AppKit
import PowerMateDriver

final class Knob {
    /// Volume change per knob tick at slow speed (1%).
    static let baseStep: Float = 0.01
    /// Spinning faster than this many ticks per second starts to accelerate.
    static let accelerationStart = 20.0
    /// Upper bound on the speed multiplier (3% per tick).
    static let maxMultiplier = 3.0

    let driver = PowerMateDriver()
    let volume: Volume
    let led: LED
    var ledFollowsVolume = true {
        didSet { updateLED() }
    }
    /// Called on the main thread when the connection state changes.
    var onConnectionChange: (() -> Void)?

    init(volume: Volume) {
        self.volume = volume
        self.led = LED(driver: driver)

        driver.onRotate = { [weak self] delta, rate in
            self?.volume.adjust(by: Float(delta) * Knob.baseStep * Float(Knob.multiplier(rate: rate)))
        }
        // A press is a mute toggle whatever its length, so there is no long-press or
        // double-click handling (and no delay waiting to tell them apart).
        driver.onButtonDown = { [weak self] in self?.volume.toggleMute() }
        driver.onConnect = { [weak self] in
            self?.led.disablePulse()
            self?.updateLED()
            self?.onConnectionChange?()
        }
        driver.onDisconnect = { [weak self] in self?.onConnectionChange?() }

        // Release the device while the display sleeps. Upstream found that holding it open makes
        // the PowerMate signal USB remote wake over and over, turning the display back on.
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.led.offNow()
            self?.driver.stop()
        }
        center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.driver.start()
        }
        driver.start()
    }

    var isConnected: Bool { driver.isConnected }

    /// Mild acceleration: 1x up to accelerationStart ticks/s, rising linearly to maxMultiplier.
    static func multiplier(rate: Double?) -> Double {
        guard let rate, rate > accelerationStart else { return 1 }
        return min(maxMultiplier, 1 + (rate - accelerationStart) / 40)
    }

    func updateLED() {
        guard driver.isConnected else { return }
        guard ledFollowsVolume, !volume.isMuted, let level = volume.level else {
            led.set(0)
            return
        }
        led.set(UInt8((level * 255).rounded()))
    }
}
