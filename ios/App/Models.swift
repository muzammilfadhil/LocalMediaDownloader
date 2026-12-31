import Foundation

enum Platform: UInt32, Codable {
    case invalid = 0, direct, youtube, spotify, tiktok, instagram, platformMedia
    var title: String {
        switch self {
        case .invalid: return "Invalid link"
        case .direct: return "Direct media"
        case .youtube: return "YouTube"
        case .spotify: return "Spotify"
        case .tiktok: return "TikTok"
        case .instagram: return "Instagram"
        case .platformMedia: return "Platform-hosted media"
        }
    }
    static func detect(_ url: URL) -> Platform {
        guard url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil else { return .invalid }
        return url.absoluteString.withCString { Platform(rawValue: mudlo_classify($0)) ?? .invalid }
    }
}

struct MediaVariant: Codable, Identifiable, Hashable {
    var id = UUID()
    var label: String
    var url: URL
    var format: String
    var bytes: Int64?
    var bitrateKbps: Int?
    var height: Int?
    var isAudio: Bool
    var isPreview: Bool? = nil
    // Manifest ID is generated locally, not required from user.
    enum CodingKeys: String, CodingKey { case label, url, format, bytes, bitrateKbps, height, isAudio, isPreview }
    func estimatedSize(duration: Double?) -> Int64? {
        if let bytes, bytes > 0 { return bytes }
        guard let duration, duration.isFinite, duration > 0, duration < 1e9,
              let bitrateKbps, bitrateKbps > 0 else { return nil }
        return Int64(clamping: mudlo_estimate_bytes(UInt64(duration * 1000), UInt64(bitrateKbps)))
    }

    var qualityDescription: String {
        var details = [label, format.uppercased()]
        if let height, height > 0, !label.contains("\(height)p") { details.append("\(height)p") }
        if let bitrateKbps, bitrateKbps > 0, !label.contains("\(bitrateKbps) kbps") {
            details.append("\(bitrateKbps) kbps")
        }
        return details.joined(separator: " · ")
    }
}

struct MediaItem: Codable, Identifiable {
    var id = UUID()
    var title: String
    var author: String?
    var duration: Double?
    var sourceURL: URL?
    var variants: [MediaVariant]
    enum CodingKeys: String, CodingKey { case title, author, duration, sourceURL, variants }
}
struct MediaCollection: Codable {
    var title: String
    var items: [MediaItem]
}
enum JobState: String, Codable { case queued, downloading, paused, finished, failed, canceled }
struct DownloadJob: Codable, Identifiable {
    var id = UUID()
    var title: String
    var variant: MediaVariant
    var folder: String
    var estimate: Int64?
    var state: JobState = .queued
    var received: Int64 = 0
    var total: Int64 = 0
    var relativeFile: String?
    var error: String?
}
enum FolderMode: String, CaseIterable, Identifiable {
    case general = "Default folder", collection = "One folder per collection", custom = "Custom folder"
    var id: String { rawValue }
}
enum ToolError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(s) = self { return s }; return nil }
}
func sizeText(_ bytes: Int64?) -> String {
    guard let bytes, bytes > 0 else { return "Unknown size" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
