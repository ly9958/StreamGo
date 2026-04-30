import Foundation
import AVFoundation

/// Represents a media item (local file or stream URL) in the player library.
struct MediaItem: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var url: URL
    var fileSize: Int64?
    var duration: TimeInterval?
    var thumbnailData: Data?
    var dateAdded: Date
    var lastPlayed: Date?
    var playProgress: TimeInterval = 0
    var isFavorite: Bool = false
    var subtitleURLs: [URL] = []
    var audioTrackNames: [String] = []
    var resolutionOptions: [ResolutionOption] = []
    var tags: [String] = []

    /// Stream protocol type inferred from URL scheme.
    var streamProtocol: StreamProtocol {
        switch url.pathExtension.lowercased() {
        case "m3u8": return .hls
        case "mp4", "mov", "m4v": return .mp4
        default:
            if let scheme = url.scheme?.lowercased() {
                switch scheme {
                case "rtmp": return .rtmp
                case "rtsp": return .rtsp
                default: break
                }
            }
            return .unknown
        }
    }

    var isStream: Bool {
        streamProtocol != .mp4 && streamProtocol != .unknown
    }

    init(id: UUID = UUID(),
         title: String,
         url: URL,
         fileSize: Int64? = nil,
         duration: TimeInterval? = nil,
         thumbnailData: Data? = nil,
         dateAdded: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.fileSize = fileSize
        self.duration = duration
        self.thumbnailData = thumbnailData
        self.dateAdded = dateAdded
    }

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

enum StreamProtocol: String, Codable, CaseIterable {
    case hls = "HLS"
    case mp4 = "MP4"
    case rtmp = "RTMP"
    case rtsp = "RTSP"
    case unknown = "Unknown"
}

struct ResolutionOption: Identifiable, Codable, Hashable {
    let id: UUID
    var label: String          // e.g. "1080p", "720p"
    var url: URL?              // Alternate stream URL for this resolution
    var bitrate: Int?          // in kbps

    init(id: UUID = UUID(), label: String, url: URL? = nil, bitrate: Int? = nil) {
        self.id = id
        self.label = label
        self.url = url
        self.bitrate = bitrate
    }
}
