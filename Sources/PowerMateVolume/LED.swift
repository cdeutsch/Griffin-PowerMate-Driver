//
//  LED.swift
//  Drives the PowerMate's blue LED. Each command is a blocking USB control request, so they
//  run on a background queue and are coalesced: rapid knob turns send at most ~20 per second.
//

import Foundation
import PowerMateDriver

final class LED {
    private let driver: PowerMateDriver
    private let queue = DispatchQueue(label: "PowerMateVolume.led")
    private let lock = NSLock()
    private var pending: UInt8?
    private var scheduled = false

    init(driver: PowerMateDriver) {
        self.driver = driver
    }

    /// Request a brightness (0 to 255). Only the latest request is sent.
    func set(_ brightness: UInt8) {
        lock.lock()
        pending = brightness
        let needsSchedule = !scheduled
        scheduled = true
        lock.unlock()
        guard needsSchedule else { return }
        queue.asyncAfter(deadline: .now() + 0.05) { [self] in
            lock.lock()
            let value = pending
            pending = nil
            scheduled = false
            lock.unlock()
            if let value { _ = driver.setLEDBrightness(value) }
        }
    }

    /// Stop the firmware's own pulsing so the LED holds a steady brightness. Call on connect.
    func disablePulse() {
        queue.async { [driver] in _ = driver.setLEDPulseAwake(false) }
    }

    /// Turn the LED off now, before the device is released (e.g. at display sleep).
    func offNow() {
        lock.lock()
        pending = nil
        lock.unlock()
        queue.sync {
            _ = driver.setLEDPulseAwake(false)
            _ = driver.setLEDBrightness(0)
        }
    }
}
