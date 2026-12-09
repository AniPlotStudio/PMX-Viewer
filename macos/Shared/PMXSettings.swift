import Foundation

/// User settings: shared by the app and both extensions, stored as a JSON file in the App Group container
struct PMXSettings: Codable, Equatable {
    /// Mouse wheel: false = scroll forward zooms in, true = scroll forward zooms out
    var invertWheelZoom = false
    /// Trackpad two-finger swipe: false = zoom, true = pan
    var trackpadScrollPans = false
    /// Reverse the drag-to-rotate direction
    var invertOrbit = false
    /// Use a dark background on open
    var darkBackground = false
    /// Show the ground on open
    var showFloor = false

    /// The App Group name is built from the team ID at compile time (PMXAppGroup in Info.plist), so building under another team needs no code change
    static var groupID: String? { Bundle.main.object(forInfoDictionaryKey: "PMXAppGroup") as? String }

    static var fileURL: URL? {
        guard let groupID else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("settings.json")
    }

    static func load(from url: URL? = fileURL) -> PMXSettings {
        guard let url, let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(PMXSettings.self, from: data) else { return PMXSettings() }
        return s
    }

    func save(to url: URL? = PMXSettings.fileURL) {
        guard let url, let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
