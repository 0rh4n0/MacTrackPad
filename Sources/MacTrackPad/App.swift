import AppKit
import ServiceManagement
import SwiftUI
import TrackCore

@main
struct MacTrackPadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var settings = Settings.shared

    var body: some Scene {
        MenuBarExtra {
            SettingsView(c: delegate.controller)
        } label: {
            Image(nsImage: .trackpadGlyph(enabled: settings.enabled))
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor lazy var controller = Controller()
    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyDockPolicy()
        _ = controller
    }

    private var window: NSWindow?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { showSettingsWindow() }
        return false
    }

    @MainActor private func showSettingsWindow() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(c: controller).padding(.top, 16)))
            w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    static func applyDockPolicy() {
        NSApp.setActivationPolicy(Settings.shared.showInDock ? .regular : .accessory)
    }
}

final class Live: ObservableObject { @Published var touches: [Touch] = [] }

@MainActor
final class Controller: ObservableObject {
    let settings = Settings.shared
    let live = Live()
    var showTouches = false
    @Published var frontApp = NSWorkspace.shared.frontmostApplication
    private let hud = HUD()
    private var engines: [Int: GestureEngine] = [:]
    private var slideValue: Double?

    init() {
        Multitouch.onFrame = { [weak self] device, touches, time in
            MainActor.assumeIsolated { self?.frame(device: device, touches: touches, time: time) }
        }
        if !Multitouch.start() { NSLog("MacTrackPad: no multitouch devices found") }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            // Devices come back a moment after wake and must be re-registered.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Multitouch.start() }
        }
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app != .current else { return }
            MainActor.assumeIsolated { self?.frontApp = app }
        }
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func frame(device: Int, touches: [Touch], time: Double) {
        if showTouches { live.touches = touches }
        guard settings.enabled else { return }
        let engine = engines[device] ?? GestureEngine()
        engines[device] = engine
        engine.edgeWidth = settings.edgeWidth
        engine.sensitivity = settings.sensitivity
        engine.process(touches, time: time).forEach(handle)
    }

    private func handle(_ event: GestureEvent) {
        switch event {
        case .cornerDoubleTap(let corner):
            let config = settings.config(for: corner, app: frontApp?.bundleIdentifier)
            guard config.action != .none else { return }
            haptic()
            hud.show(config.action.symbol, Actions.run(config))
        case .mediaTap(let tap):
            guard settings.edgeSliders else { return }
            let (key, symbol, title) = switch tap {
            case .previous: (Keys.previous, "backward.fill", "Previous")
            case .playPause: (Keys.play, "playpause.fill", "Play / Pause")
            case .next: (Keys.next, "forward.fill", "Next")
            }
            Keys.media(key)
            haptic()
            hud.show(symbol, title)
        case .slide(let edge, let delta):
            guard settings.edgeSliders else { return }
            let isVolume = edge == .right
            let old = slideValue ?? (isVolume ? Audio.volume : Brightness.value)
            let value = min(1, max(0, old + delta))
            slideValue = value
            if isVolume { Audio.volume = value } else { Brightness.value = value }
            if Int(value * 16) != Int(old * 16) { haptic() }
            hud.show(isVolume ? (value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill") : "sun.max.fill",
                     isVolume ? "Volume" : "Brightness", value: value)
        case .slideEnded:
            slideValue = nil
        }
    }

    private func haptic() {
        guard (1...3).contains(settings.haptics) else { return }
        let pattern: [NSHapticFeedbackManager.FeedbackPattern] = [.alignment, .generic, .levelChange]
        NSHapticFeedbackManager.defaultPerformer.perform(pattern[settings.haptics - 1], performanceTime: .now)
    }
}

// MARK: - HUD

final class HUDModel: ObservableObject {
    @Published var symbol = ""
    @Published var title = ""
    @Published var value: Double?
    @Published var visible = false
}

@MainActor
final class HUD {
    private let model = HUDModel()
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private var hideWork: DispatchWorkItem?

    init() {
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: HUDView(model: model))
    }

    func show(_ symbol: String, _ title: String, value: Double? = nil) {
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
            model.symbol = symbol
            model.title = title
            model.value = value
            model.visible = true
        }
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + 60))
        }
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [model] in
            withAnimation(.smooth(duration: 0.4)) { model.visible = false }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}

struct HUDView: View {
    @ObservedObject var model: HUDModel
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: model.symbol)
                .font(.title2.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 8) {
                Text(model.title).font(.callout.weight(.semibold))
                if let v = model.value { LevelBar(value: v) }
            }
        }
        .padding(.horizontal, 20)
        .frame(width: 260, height: 64)
        .glass(32)
        .environment(\.colorScheme, .dark)
        .scaleEffect(model.visible ? 1 : 0.8)
        .opacity(model.visible ? 1 : 0)
        .blur(radius: model.visible ? 0 : 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LevelBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white).frame(width: max(6, g.size.width * value))
                }
        }
        .frame(height: 6)
        .animation(.spring(duration: 0.25), value: value)
    }
}

extension View {
    /// Liquid Glass on macOS 26+, frosted material before that.
    @ViewBuilder func glass(_ radius: CGFloat = 14, tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint), in: .rect(cornerRadius: radius))
        } else {
            background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }

    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

// MARK: - Settings popover

struct SettingsView: View {
    @ObservedObject var c: Controller
    @ObservedObject private var s = Settings.shared
    @State private var editingApp = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var trusted = AXIsProcessTrusted()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .glass(16, tint: s.enabled ? .orange : .gray)
                VStack(alignment: .leading, spacing: 0) {
                    Text("MacTrackPad").font(.headline)
                    Text(s.enabled ? "Hot zones active" : "Paused").font(.caption).foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
                Spacer()
                Toggle("Enabled", isOn: $s.enabled.animation(.smooth)).toggleStyle(.switch).labelsHidden()
            }
            if !trusted {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill").foregroundStyle(.yellow)
                    Text("Grant Accessibility so media keys, Spotlight and lock work.").font(.caption).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Open") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                    .glassButton(prominent: true).tint(.yellow).controlSize(.small)
                }
                .padding(10).glass(14, tint: .yellow.opacity(0.15))
            }
            Group {
                Visualizer(live: c.live, edgeWidth: s.edgeWidth)
                    .onAppear { c.showTouches = true; trusted = AXIsProcessTrusted() }
                    .onDisappear { c.showTouches = false }
                corners
                sliders
            }
            .disabled(!s.enabled).opacity(s.enabled ? 1 : 0.45).saturation(s.enabled ? 1 : 0)
            Toggle("Show in Dock", isOn: $s.showInDock)
                .onChange(of: s.showInDock) { AppDelegate.applyDockPolicy() }
                .font(.callout)
            HStack {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); loginError = nil }
                        catch { loginError = error.localizedDescription }
                    }
                Spacer()
                Button("Quit", systemImage: "power") { NSApp.terminate(nil) }.glassButton().controlSize(.small)
            }
            .font(.callout)
            .padding(.top, 2)
            if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
        }
        .padding(16)
        .frame(width: 360)
    }

    private var corners: some View {
        let app = c.frontApp
        let appID = editingApp ? app?.bundleIdentifier : nil
        return VStack(alignment: .leading, spacing: 8) {
            Picker("Profile", selection: $editingApp) {
                Text("All apps").tag(false)
                Text(app?.localizedName ?? "Current app").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            if let appID, s.appProfiles[appID] == nil {
                Button("Create corner profile for \(app?.localizedName ?? appID)", systemImage: "plus") {
                    withAnimation(.smooth) { s.appProfiles[appID] = s.corners }
                }
                .glassButton(prominent: true).tint(.orange)
                .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow { cell(.topLeft, appID); cell(.topRight, appID) }
                    GridRow { cell(.bottomLeft, appID); cell(.bottomRight, appID) }
                }
                if let appID {
                    Button("Remove profile", systemImage: "trash", role: .destructive) {
                        withAnimation(.smooth) { s.appProfiles[appID] = nil }
                    }
                    .glassButton().controlSize(.small)
                }
            }
        }
        .animation(.smooth, value: editingApp)
    }

    private func cell(_ corner: Corner, _ appID: String?) -> some View {
        CornerCell(corner: corner, config: Binding(
            get: { s.config(for: corner, app: appID) },
            set: { value in
                if let appID { s.appProfiles[appID, default: s.corners][corner.rawValue] = value }
                else { s.corners[corner.rawValue] = value }
            }))
    }

    private var sliders: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Edge sliders (volume, brightness, media)", isOn: $s.edgeSliders)
            LabeledContent("Sensitivity") { Slider(value: $s.sensitivity, in: 0...1) }
            LabeledContent("Edge width \(Int(s.edgeWidth * 100))%") { Slider(value: $s.edgeWidth, in: 0.05...0.25) }
            LabeledContent("Haptics") {
                Picker("Haptics", selection: $s.haptics) {
                    Text("Off").tag(0); Text("Light").tag(1); Text("Medium").tag(2); Text("Strong").tag(3)
                }
                .pickerStyle(.segmented).labelsHidden()
            }
        }
        .font(.callout)
        .tint(.orange)
        .padding(12)
        .glass(16)
    }
}

struct CornerCell: View {
    let corner: Corner
    @Binding var config: CornerConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(corner.rawValue.replacingOccurrences(of: "([A-Z])", with: " $1", options: .regularExpression).capitalized)
                .font(.caption).foregroundStyle(.secondary)
            Picker("Action", selection: $config.action) {
                ForEach(CornerAction.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .labelsHidden()
            if config.action == .shortcut || config.action == .appleScript {
                TextField(config.action == .shortcut ? "Shortcut name" : "AppleScript source", text: $config.argument)
                    .textFieldStyle(.roundedBorder).font(.caption)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(14, tint: config.action == .none ? nil : .orange.opacity(0.12))
        .animation(.smooth, value: config.action)
    }
}

/// Live view of the trackpad: zones scaled to the edge width plus current finger positions.
struct Visualizer: View {
    @ObservedObject var live: Live
    let edgeWidth: Double

    var body: some View {
        Canvas { ctx, size in
            let W = size.width, H = size.height, w = edgeWidth
            let gap = 3.0
            func zone(_ r: CGRect, _ c: Color) {
                ctx.fill(Path(roundedRect: r.insetBy(dx: gap, dy: gap), cornerRadius: 10),
                         with: .linearGradient(Gradient(colors: [c.opacity(0.45), c.opacity(0.15)]),
                                               startPoint: r.origin, endPoint: CGPoint(x: r.maxX, y: r.maxY)))
            }
            zone(CGRect(x: W * (1 - w), y: H * w, width: W * w, height: H * (1 - 2 * w)), .cyan)
            zone(CGRect(x: W * w, y: 0, width: W * (1 - 2 * w), height: H * w), .cyan)
            zone(CGRect(x: W * w, y: H * (1 - w), width: W * (1 - 2 * w), height: H * w), .purple)
            for (x, y) in [(0, 0), (1 - w, 0), (0, 1 - w), (1 - w, 1 - w)] {
                zone(CGRect(x: W * x, y: H * y, width: W * w, height: H * w), .orange)
            }
            let icon = { (name: String) in Text(Image(systemName: name)).font(.caption2).foregroundStyle(.secondary) }
            ctx.draw(icon("speaker.wave.2.fill"), at: CGPoint(x: W * (1 - w / 2), y: H / 2))
            ctx.draw(icon("sun.max.fill"), at: CGPoint(x: W / 2, y: H * w / 2))
            ctx.draw(icon("playpause.fill"), at: CGPoint(x: W / 2, y: H * (1 - w / 2)))
            for t in live.touches {
                let p = CGPoint(x: t.x * W, y: (1 - t.y) * H)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)),
                         with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]), center: p, startRadius: 0, endRadius: 16))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(.white))
            }
        }
        .padding(6)
        .frame(height: 200)
        .glass(18)
    }
}
