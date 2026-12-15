# PowerMate Volume

A small macOS menu bar app that turns a Griffin PowerMate (USB, VID `0x077d`, PID `0x0410`) into a volume knob. It runs natively on Apple Silicon and Intel, macOS 13 or later.

- **Turn** to change the volume: 1% per tick, up to 3% per tick when you spin fast.
- **Press** to mute, and press again to unmute at the previous level. Turning the knob also unmutes, like the keyboard volume keys.
- **LED** brightness follows the volume and turns off when muted (can be switched off in the menu).
- Follows the current output device, so switching to headphones or AirPods just works.
- Reconnects on its own after the PowerMate is unplugged and plugged back in, and after sleep.

This is a trimmed fork of [Griffin-PowerMate-Driver](https://github.com/jameslockman/Griffin-PowerMate-Driver) by James Lockman. It keeps his HID driver and LED code and replaces the menu bar agent with a much smaller one that does only volume.

## What it does not do

This build is meant to be easy to audit, so it leaves out everything a volume knob does not need:

- No network access of any kind: no update checks, telemetry or analytics.
- No audio capture or process taps.
- No shell commands or scripts.
- No keyboard or mouse monitoring.
- No third-party dependencies.

The app is about 450 lines of Swift in `Sources/PowerMateVolume`, plus the upstream driver (`Sources/PowerMateDriver`, unchanged) and two small C helpers (`Sources/CPowerMateLED`, unchanged, and `Sources/CAudioVolume`).

## Permissions

| When | Permission | Why |
| --- | --- | --- |
| Default mode | None | The PowerMate is not a keyboard or mouse, so reading it needs no Input Monitoring. Volume and mute are set through CoreAudio, which needs no permission. |
| Only if you turn on **Use Media Keys** | Accessibility | That mode sends the same volume up, volume down and mute key presses as your keyboard, so macOS shows its volume display. macOS only delivers synthesized key presses from apps allowed under Privacy & Security > Accessibility. The app asks when you turn the option on, explains why first, and keeps using CoreAudio until access is granted. |
| Only if you turn on **Launch at Login** | Login item | Registered with `SMAppService`. macOS may ask you to approve it in System Settings > General > Login Items. |

The app is signed with the hardened runtime and no entitlements.

## Install

1. Build it (below), or use a build you signed yourself.
2. Move `dist/PowerMate Volume.app` to `/Applications` and open it.
3. A speaker icon appears in the menu bar. It is dimmed while no PowerMate is connected.

If the old PowerMate Agent or Griffin's own software is installed, quit it first: only one app can hold the PowerMate at a time.

### Menu

- Connection status, and the current volume and output device
- **Use Media Keys (Shows Volume HUD)**: off by default. See Permissions.
- **LED Follows Volume**: on by default.
- **Launch at Login**
- About, Quit

## Build

Requires Xcode or the Xcode command line tools (Swift 5.9 or later).

```bash
scripts/build.sh
```

This builds a universal (arm64 + x86_64) binary and puts `PowerMate Volume.app` in `dist/`. With no signing identity configured it signs ad-hoc, which is enough to run it on the Mac that built it.

### Signing and notarizing with your Developer ID

```bash
cp scripts/signing.env.example scripts/signing.env
```

Set `PM_SIGN_IDENTITY` in `scripts/signing.env` (gitignored) to your identity from `security find-identity -v -p codesigning`. Environment variables of the same name override the file.

To notarize, store your notary credentials in the keychain once, then build with `--notarize`:

```bash
xcrun notarytool store-credentials PowerMateVolume --apple-id you@example.com --team-id TEAMID1234
```

```bash
scripts/build.sh --notarize
```

The app-specific password lives in your login keychain, so there is no secret in any file in this repo.

## Notes

- **Sleep:** the app releases the PowerMate while the display sleeps and takes it back on wake. Upstream found that holding it open during display sleep makes the PowerMate keep waking the Mac.
- **Outputs without a mute control** (some HDMI and USB devices): pressing the knob saves the volume and sets it to 0, and pressing again restores it.
- **Volume level:** set through the "virtual main volume" the keyboard volume keys use when the device offers it. Its CoreAudio function is no longer in Apple's public headers, so `CAudioVolume.c` declares it by hand. Many devices, including MacBook Pro speakers on macOS 15 and later, no longer offer it, so the app falls back to the device's main volume control, then to its left and right channel controls.

- **Icon:** drawn in code by `scripts/make-icon.swift` (an original drawing, not Griffin's artwork). After changing it, run `scripts/make-icon.sh` to regenerate the committed `scripts/AppIcon.icns`.

## License

MIT. See [LICENSE](LICENSE). Original driver and LED code by James Lockman.
