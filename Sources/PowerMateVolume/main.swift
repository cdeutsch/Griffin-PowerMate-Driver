//
//  main.swift
//  PowerMate Volume: a menu bar app that turns a Griffin PowerMate into a volume knob.
//
//  No network access, no audio capture, no shell commands, no keyboard monitoring.
//

import AppKit

let app = NSApplication.shared
// No Dock icon. Info.plist sets LSUIElement too; this covers running the bare binary.
app.setActivationPolicy(.accessory)

let volume = Volume()
let knob = Knob(volume: volume)
let statusMenu = StatusMenu(knob: knob)

volume.onChange = {
    statusMenu.refresh()
    knob.updateLED()
}
knob.onConnectionChange = { statusMenu.refresh() }

app.run()
