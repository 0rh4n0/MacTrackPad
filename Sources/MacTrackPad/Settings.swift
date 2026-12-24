import Foundation
import TrackCore

typealias CornerMap = [String: CornerConfig]   // keyed by Corner.rawValue

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var enabled: Bool { didSet { d.set(enabled, forKey: "enabled") } }
    @Published var edgeSliders: Bool { didSet { d.set(edgeSliders, forKey: "edgeSliders") } }
    @Published var edgeWidth: Double { didSet { d.set(edgeWidth, forKey: "edgeWidth") } }
    @Published var sensitivity: Double { didSet { d.set(sensitivity, forKey: "sensitivity") } }
    @Published var haptics: Int { didSet { d.set(haptics, forKey: "haptics") } }   // 0 off … 3 strong
    @Published var showInDock: Bool { didSet { d.set(showInDock, forKey: "showInDock") } }
    @Published var corners: CornerMap { didSet { save(corners, "corners") } }
    /// Per-app corner overrides, keyed by bundle identifier.
    @Published var appProfiles: [String: CornerMap] { didSet { save(appProfiles, "appProfiles") } }

    static let defaultCorners: CornerMap = [
        Corner.topLeft.rawValue: CornerConfig(action: .missionControl),
        Corner.topRight.rawValue: CornerConfig(action: .showDesktop),
        Corner.bottomLeft.rawValue: CornerConfig(action: .muteSound),
        Corner.bottomRight.rawValue: CornerConfig(action: .screenshot),
    ]

    private init() {
        d.register(defaults: ["enabled": true, "edgeSliders": true, "edgeWidth": 0.12, "sensitivity": 0.5, "haptics": 2])
        enabled = d.bool(forKey: "enabled")
        edgeSliders = d.bool(forKey: "edgeSliders")
        edgeWidth = d.double(forKey: "edgeWidth")
        sensitivity = d.double(forKey: "sensitivity")
        haptics = d.integer(forKey: "haptics")
        showInDock = d.bool(forKey: "showInDock")
        corners = Self.load("corners") ?? Self.defaultCorners
        appProfiles = Self.load("appProfiles") ?? [:]
    }

    func config(for corner: Corner, app: String?) -> CornerConfig {
        let map = app.flatMap { appProfiles[$0] } ?? corners
        return map[corner.rawValue] ?? CornerConfig()
    }

    private func save<T: Encodable>(_ value: T, _ key: String) { d.set(try? JSONEncoder().encode(value), forKey: key) }
    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
