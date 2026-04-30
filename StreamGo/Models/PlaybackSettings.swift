import Foundation
import SwiftUI

/// Centralized playback and app settings — all features unlocked permanently.
final class PlaybackSettings: ObservableObject {
    static let shared = PlaybackSettings()

    // ── Playback ──────────────────────────────────────
    @Published var playbackSpeed: Float = 1.0           // 0.5, 0.75, 1.0, 1.25, 1.5, 2.0
    @Published var preferredDecoder: DecoderMode = .auto
    @Published var autoPlayNext: Bool = true
    @Published var resumePlayback: Bool = true
    @Published var subtitleLanguage: String = "off"

    // ── Playlist ──────────────────────────────────────
    @Published var playlistMode: PlaylistMode = .sequential

    // ── Appearance ────────────────────────────────────
    @Published var isDarkMode: Bool = true
    @Published var posterGridColumns: Int = 3
    @Published var showHiddenFiles: Bool = false

    // ── ALL FEATURES UNLOCKED — no in-app purchase logic ──
    @Published var pipEnabled: Bool = true
    @Published var backgroundPlaybackEnabled: Bool = true
    @Published var backgroundRecordingEnabled: Bool = true
    @Published var multiWindowEnabled: Bool = true
    @Published var jsScriptingEnabled: Bool = true
    @Published var recordingEnabled: Bool = true
    @Published var wifiTransferEnabled: Bool = true

    // ── Network ───────────────────────────────────────
    @Published var streamBufferSize: Int = 4096         // KB
    @Published var streamTimeout: TimeInterval = 30     // seconds
    @Published var useProxy: Bool = false
    @Published var proxyHost: String = ""
    @Published var proxyPort: Int = 1080

    /// All playback speed options available to the user.
    let availableSpeeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    private init() {
        loadFromDisk()
    }

    // MARK: - Persistence

    private let defaults = UserDefaults.standard

    func save() {
        defaults.set(playbackSpeed, forKey: "playbackSpeed")
        defaults.set(preferredDecoder.rawValue, forKey: "preferredDecoder")
        defaults.set(autoPlayNext, forKey: "autoPlayNext")
        defaults.set(resumePlayback, forKey: "resumePlayback")
        defaults.set(subtitleLanguage, forKey: "subtitleLanguage")
        defaults.set(playlistMode.rawValue, forKey: "playlistMode")
        defaults.set(isDarkMode, forKey: "isDarkMode")
        defaults.set(posterGridColumns, forKey: "posterGridColumns")
        defaults.set(showHiddenFiles, forKey: "showHiddenFiles")
        defaults.set(streamBufferSize, forKey: "streamBufferSize")
        defaults.set(streamTimeout, forKey: "streamTimeout")
    }

    private func loadFromDisk() {
        playbackSpeed = defaults.float(forKey: "playbackSpeed").nonZero ?? 1.0
        preferredDecoder = DecoderMode(rawValue: defaults.string(forKey: "preferredDecoder") ?? "") ?? .auto
        autoPlayNext = defaults.object(forKey: "autoPlayNext") as? Bool ?? true
        resumePlayback = defaults.object(forKey: "resumePlayback") as? Bool ?? true
        subtitleLanguage = defaults.string(forKey: "subtitleLanguage") ?? "off"
        playlistMode = PlaylistMode(rawValue: defaults.string(forKey: "playlistMode") ?? "") ?? .sequential
        isDarkMode = defaults.object(forKey: "isDarkMode") as? Bool ?? true
        posterGridColumns = defaults.integer(forKey: "posterGridColumns").nonZero ?? 3
        showHiddenFiles = defaults.bool(forKey: "showHiddenFiles")
        streamBufferSize = defaults.integer(forKey: "streamBufferSize").nonZero ?? 4096
        streamTimeout = defaults.double(forKey: "streamTimeout").nonZero ?? 30
    }
}

// MARK: - Supporting Types

enum DecoderMode: String, CaseIterable, Identifiable {
    case auto = "Auto"
    case hardware = "Hardware"
    case software = "Software"

    var id: String { rawValue }
}

enum PlaylistMode: String, CaseIterable, Identifiable {
    case sequential = "Sequential"
    case shuffle = "Shuffle"
    case loopSingle = "Loop One"
    case loopAll = "Loop All"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .sequential: return "arrow.forward"
        case .shuffle:    return "shuffle"
        case .loopSingle: return "repeat.1"
        case .loopAll:    return "repeat"
        }
    }
}

private extension Float {
    var nonZero: Float? { self == 0 ? nil : self }
}

private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}

private extension Double {
    var nonZero: Double? { self == 0 ? nil : self }
}
