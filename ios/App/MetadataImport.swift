import Foundation

// Offline adapters read display metadata only. A download requires an authorized manifest.
enum MetadataImport {
    private typealias Object = [String: Any]

    static let limit = 4_000_000
    private static let itemLimit = 1_000

    static func read(_ url: URL) throws -> MediaCollection {
        guard url.pathExtension.lowercased() != "xz" else {
            throw ToolError.message("Import an uncompressed Instaloader JSON file (.json).")
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try parse(file.read(upToCount: limit + 1) ?? Data())
    }

    static func parse(_ data: Data) throws -> MediaCollection {
        guard data.count <= limit else { throw ToolError.message("Collection files must be at most 4 MB.") }
        let document = try JSONSerialization.jsonObject(with: data)
        if let object = document as? Object {
            if object["items"] != nil { return try Provider.readManifest(data) }
            if let info = object["instaloader"] as? Object { return try instagram(object, info: info) }
            if object["extractor"] != nil || object["extractor_key"] != nil || object["_version"] != nil {
                return try ytDLP(object)
            }
            if let status = object["status"] as? String, status == "error" {
                throw ToolError.message("This TikTok metadata file contains an error response.")
            }
            let content = (object["result"] as? Object) ?? object
            if let entries = content["itemList"] as? [Any] {
                return try collection("TikTok collection", rows: entries, map: tiktokItem)
            }
            if let item = tiktokItem(content) {
                return MediaCollection(title: item.title, items: [item])
            }
        }
        if let songs = document as? [Any] {
            return try collection("Spotify collection", rows: songs, map: spotifyItem)
        }
        throw ToolError.message("Unsupported collection file. Import an authorized manifest or a supported metadata export.")
    }

    private static func collection(_ title: String, rows: [Any], map: (Object) -> MediaItem?) throws -> MediaCollection {
        guard rows.count <= itemLimit else { throw ToolError.message("A collection can contain up to 1000 entries.") }
        let items = rows.compactMap { ($0 as? Object).flatMap(map) }
        guard !items.isEmpty else { throw ToolError.message("The collection has no supported metadata entries.") }
        return MediaCollection(title: title, items: items)
    }

    private static func ytDLP(_ object: Object) throws -> MediaCollection {
        func item(_ row: Object) -> MediaItem? {
            guard row["entries"] == nil, let title = text(row["title"]) else { return nil }
            let source = text(row["webpage_url"]).flatMap { URL(string: $0) }
            let pageHosts = ["www.youtube.com", "m.youtube.com", "music.youtube.com", "youtube.com", "youtu.be"]
            let page = source.flatMap { url in
                Platform.detect(url) == .youtube && pageHosts.contains(url.host?.lowercased() ?? "") ? url : nil
            }
            return MediaItem(title: title, author: text(row["uploader"]) ?? text(row["channel"]),
                             duration: seconds(row["duration"]), sourceURL: page, variants: [])
        }
        let title = text(object["title"]) ?? "yt-dlp collection"
        return try collection(title, rows: (object["entries"] as? [Any]) ?? [object], map: item)
    }

    private static func spotifyItem(_ song: Object) -> MediaItem? {
        guard let id = identifier(song["song_id"], allowed: ""), let title = text(song["name"]) else { return nil }
        let artists = (song["artists"] as? [String])?.joined(separator: ", ")
        return MediaItem(title: title, author: text(artists), duration: seconds(song["duration"]),
                         sourceURL: URL(string: "https://open.spotify.com/track/\(id)"), variants: [])
    }

    private static func instagram(_ object: Object, info: Object) throws -> MediaCollection {
        guard info["node_type"] as? String == "Post", let post = object["node"] as? Object,
              let code = identifier(post["shortcode"] ?? post["code"], allowed: "-_") else {
            throw ToolError.message("This Instaloader import supports Post JSON exports.")
        }
        let edges = (post["edge_media_to_caption"] as? Object)?["edges"] as? [Object]
        let caption = (edges?.first?["node"] as? Object)?["text"]
        let title = text(caption) ?? text(post["caption"]) ?? "Instagram post \(code)"
        let owner = (post["owner"] as? Object)?["username"]
        let item = MediaItem(title: title, author: text(owner), duration: seconds(post["video_duration"]),
                             sourceURL: URL(string: "https://www.instagram.com/p/\(code)/"), variants: [])
        return MediaCollection(title: title, items: [item])
    }

    private static func tiktokItem(_ row: Object) -> MediaItem? {
        guard let author = row["author"] as? Object,
              let id = identifier(row["id"], allowed: ""),
              id.utf8.allSatisfy({ (48...57).contains($0) }),
              let user = identifier(author["uniqueId"] ?? author["username"], allowed: "_.") else { return nil }
        let video = row["video"] as? Object
        let kind = row["type"] as? String == "image" ? "photo" : "video"
        return MediaItem(title: text(row["desc"]) ?? "TikTok post \(id)", author: text(author["nickname"]) ?? user,
                         duration: seconds(video?["duration"]),
                         sourceURL: URL(string: "https://www.tiktok.com/@\(user)/\(kind)/\(id)"), variants: [])
    }

    private static func text(_ value: Any?) -> String? {
        guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty else { return nil }
        return String(string.prefix(500))
    }

    private static func identifier(_ value: Any?, allowed: String) -> String? {
        guard let string = value as? String, !string.isEmpty, string.utf8.count <= 128,
              string.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || allowed.contains($0) }) else { return nil }
        return string
    }

    private static func seconds(_ value: Any?) -> Double? {
        guard let duration = value as? Double, duration.isFinite, duration > 0, duration < 1e9 else { return nil }
        return duration
    }
}
