import AppKit
import AudioToolbox
import CoreAudio

enum CornerAction: String, CaseIterable, Codable, Identifiable {
    case none, muteSound, muteMic, playPause, nextTrack, missionControl, showDesktop
    case spotlight, screenshot, lockScreen, sleepDisplay, shortcut, appleScript
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Nothing"
        case .muteSound: "Mute sound"
        case .muteMic: "Mute microphone"
        case .playPause: "Play / Pause"
        case .nextTrack: "Next track"
        case .missionControl: "Mission Control"
        case .showDesktop: "Show desktop"
        case .spotlight: "Spotlight"
        case .screenshot: "Screenshot"
        case .lockScreen: "Lock screen"
        case .sleepDisplay: "Sleep display"
        case .shortcut: "Run Shortcut…"
        case .appleScript: "Run AppleScript…"
        }
    }

    var symbol: String {
        switch self {
        case .none: "circle.slash"
        case .muteSound: "speaker.slash.fill"
        case .muteMic: "mic.slash.fill"
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.fill"
        case .missionControl: "rectangle.3.group"
        case .showDesktop: "menubar.dock.rectangle"
        case .spotlight: "magnifyingglass"
        case .screenshot: "camera.viewfinder"
        case .lockScreen: "lock.fill"
        case .sleepDisplay: "moon.fill"
        case .shortcut: "square.2.layers.3d"
        case .appleScript: "applescript"
        }
    }
}

struct CornerConfig: Codable, Equatable {
    var action: CornerAction = .none
    var argument = ""   // Shortcut name or AppleScript source
}

enum Actions {
    /// Runs the action and returns the HUD text.
    static func run(_ c: CornerConfig) -> String {
        switch c.action {
        case .none: return ""
        case .muteSound: return Audio.toggleMute(input: false) ? "Sound muted" : "Sound on"
        case .muteMic: return Audio.toggleMute(input: true) ? "Microphone muted" : "Microphone on"
        case .playPause: Keys.media(Keys.play)
        case .nextTrack: Keys.media(Keys.next)
        case .missionControl: exec("/System/Applications/Mission Control.app/Contents/MacOS/Mission Control")
        case .showDesktop: exec("/System/Applications/Mission Control.app/Contents/MacOS/Mission Control", "1")
        case .spotlight: Keys.press(49, .maskCommand)  // ⌘Space
        case .screenshot: exec("/usr/bin/open", "-a", "Screenshot")
        case .lockScreen:
            if let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
               let fn = dlsym(lib, "SACLockScreenImmediate") {
                _ = unsafeBitCast(fn, to: (@convention(c) () -> Int32).self)()
            } else {
                Keys.press(12, [.maskCommand, .maskControl])  // ⌃⌘Q
            }
        case .sleepDisplay: exec("/usr/bin/pmset", "displaysleepnow")
        case .shortcut: exec("/usr/bin/shortcuts", "run", c.argument)
        case .appleScript: exec("/usr/bin/osascript", "-e", c.argument)
        }
        return c.action.title.replacingOccurrences(of: "…", with: "")
    }

    static func exec(_ path: String, _ args: String...) {
        _ = try? Process.run(URL(fileURLWithPath: path), arguments: args)
    }
}

enum Keys {
    static let play: Int32 = 16, next: Int32 = 17, previous: Int32 = 18  // NX_KEYTYPE_*

    static func media(_ key: Int32) {
        for down in [true, false] {
            let state: Int32 = down ? 0xA : 0xB
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: Int((key << 16) | (state << 8)), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    static func press(_ code: CGKeyCode, _ flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }
}

enum Audio {
    private static var savedMicVolume: Float32 = 1

    private static func device(input: Bool) -> AudioObjectID {
        var id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    private static func address(_ sel: AudioObjectPropertySelector, input: Bool) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T: BitwiseCopyable>(_ sel: AudioObjectPropertySelector, input: Bool, _ value: T) -> T {
        var v = value, size = UInt32(MemoryLayout<T>.size), addr = address(sel, input: input)
        AudioObjectGetPropertyData(device(input: input), &addr, 0, nil, &size, &v)
        return v
    }

    private static func set<T: BitwiseCopyable>(_ sel: AudioObjectPropertySelector, input: Bool, _ value: T) {
        var v = value, addr = address(sel, input: input)
        AudioObjectSetPropertyData(device(input: input), &addr, 0, nil, UInt32(MemoryLayout<T>.size), &v)
    }

    static var volume: Double {
        get { Double(get(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: false, Float32(0))) }
        set {
            set(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: false, Float32(newValue))
            set(kAudioDevicePropertyMute, input: false, UInt32(newValue <= 0 ? 1 : 0))
        }
    }

    /// Toggles mute and returns the new muted state. Many built-in mics have no mute
    /// control, so input falls back to zeroing the input volume.
    static func toggleMute(input: Bool) -> Bool {
        var addr = address(kAudioDevicePropertyMute, input: input)
        if AudioObjectHasProperty(device(input: input), &addr) {
            let muted = get(kAudioDevicePropertyMute, input: input, UInt32(0)) == 0
            set(kAudioDevicePropertyMute, input: input, UInt32(muted ? 1 : 0))
            return muted
        }
        let current = get(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: true, Float32(0))
        if current > 0 { savedMicVolume = current }
        set(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: true, current > 0 ? 0 : savedMicVolume)
        return current > 0
    }
}

/// Built-in display brightness via the private DisplayServices.framework.
enum Brightness {
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    static var value: Double {
        get {
            guard let fn = dlsym(lib, "DisplayServicesGetBrightness") else { return 0 }
            var v: Float = 0
            _ = unsafeBitCast(fn, to: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)(CGMainDisplayID(), &v)
            return Double(v)
        }
        set {
            guard let fn = dlsym(lib, "DisplayServicesSetBrightness") else { return }
            _ = unsafeBitCast(fn, to: (@convention(c) (UInt32, Float) -> Int32).self)(CGMainDisplayID(), Float(newValue))
        }
    }
}
