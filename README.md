# MacTrackPad

A menu-bar app (macOS 14+) that turns the MacBook trackpad's corners and edges into hot zones, inspired by Brink.

It reads raw touches through Apple's **private** `MultitouchSupport.framework` (loaded at runtime with `dlopen`), so it can't ship on the Mac App Store. Distribute it directly, signed with Developer ID.

## Features

- **Corner double-tap.** Each of the 4 corners runs an action: nothing, mute sound, mute microphone, play/pause, next track, Mission Control, show desktop, Spotlight, screenshot, lock screen, sleep display, **run a Shortcut**, or **run an AppleScript**.
- **Edge sliders.** Rest a finger on the right edge for a moment, then slide to change volume; do the same on the top edge for built-in display brightness. A normal pointer move that starts at an edge doesn't count, and leaving the edge ends the slide. Double-tap the bottom edge for previous, play/pause or next (left, middle and right thirds). A small HUD appears while you slide, with haptic ticks (16 steps).
- **Per-app corner profiles.** Give the frontmost app its own corner actions. Apps without a profile use the "All apps" set.
- **Live trackpad visualizer** in settings. It shows the zones at the current edge width and your fingers in real time.
- Liquid Glass settings popover (macOS 26+, frosted material on older systems) with a master switch, a 2×2 corner picker, sensitivity, edge width (default 12%), haptics strength (off/light/medium/strong), show in Dock and launch at login (`SMAppService`). Settings persist in `UserDefaults`.
- **Optional Dock icon.** Turn on "Show in Dock" to get a Dock icon; clicking it opens the settings in a window.
- Gestures with two or more fingers are ignored, so system gestures keep working.
- App icon: a trackpad with glowing corner and edge zones. `scripts/make-icon.swift` renders it with CoreGraphics into `AppIcon.icns` at bundle time. The matching menu-bar template glyph is in `MenuBarIcon.swift`.

## Build and run

```sh
swift test                 # classifier / gesture unit tests
./scripts/bundle.sh        # release build → build/MacTrackPad.app (ad-hoc signed)
open build/MacTrackPad.app
```

`swift run` works for quick iteration. Launch at login needs the bundled `.app`, and stable permissions do too.
Set `SIGN_IDENTITY="Developer ID Application: …"` to sign with a real identity. Ad-hoc builds lose their Accessibility grant on each rebuild.

## Permissions

| Permission | Why |
| --- | --- |
| **Accessibility** (prompted on first launch) | Posting media keys (play/pause, next, previous), ⌘Space for Spotlight, and the ⌃⌘Q lock fallback. |
| **Automation** (prompted per target app) | Only for corner AppleScripts that control other apps. |
| None | Reading the trackpad, volume/mute (CoreAudio), brightness (DisplayServices), Mission Control/show desktop, screenshot, display sleep, Shortcuts. |

The app isn't sandboxed: private frameworks and posting events aren't allowed in the sandbox.

## Layout

- `Sources/TrackCore/Gestures.swift`: pure zone classifier and single-finger gesture state machine (unit-tested).
- `Sources/MacTrackPad/Multitouch.swift`: `MultitouchSupport` bridge (`MTDeviceCreateList`, `MTRegisterContactFrameCallback`, re-registered after wake).
- `Sources/MacTrackPad/Actions.swift`: system actions (CoreAudio, DisplayServices, media keys, …).
- `Sources/MacTrackPad/Settings.swift`: `UserDefaults`-backed settings.
- `Sources/MacTrackPad/App.swift`: menu-bar UI, HUD, haptics, and event routing.

## Known limits

- Brightness works on the built-in display only. External monitors would need DDC.
- A tap or physical click in a zone still reaches macOS as a normal click. Tap actions need a double tap, so single clicks are safe, but a fast double-click in a corner or on the bottom edge still triggers them.
- Tested on a VM without a trackpad: UI, settings and launch at login were verified. Touch handling is covered by unit tests only.

## Contributing

Issues and pull requests are welcome. Run `swift test` before opening a PR, and keep gesture logic in `TrackCore` so it stays unit-testable.

## License

[MIT](LICENSE)
