import Foundation
import UniformTypeIdentifiers

enum Provider {
    static let mediaExtensions: Set<String> = ["mp4","mov","m4v","m4a","aac","mp3","wav","flac","webm","ogg","opus","jpg","jpeg","png","heic","gif"]
    private static let playlistExtensions: Set<String> = ["m3u", "m3u8", "mpd"]
    private static let playlistTypes: Set<String> = ["application/dash+xml", "application/vnd.apple.mpegurl", "application/x-mpegurl", "audio/mpegurl", "audio/x-mpegurl", "video/mpegurl", "video/x-mpegurl"]
    // Only explicit HTTPS media URLs supplied by an authorized user, never extract protected streams.
    static func validateDirect(_ u: URL) throws {
        let platform = Platform.detect(u)
        if platform == .platformMedia {
            throw ToolError.message("Platform delivery links are unsupported. Import a file you have permission to use.")
        }
        guard platform == .direct else {
            throw ToolError.message("Provide an authorized direct HTTPS media URL, not a platform page.")
        }
        guard !playlistExtensions.contains(u.pathExtension.lowercased()) else {
            throw ToolError.message("Streaming playlists are unsupported. Provide a complete media file.")
        }
    }

    @discardableResult
    static func validateMediaResponse(_ response: URLResponse?) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse, let final = http.url, (200...299).contains(http.statusCode) else {
            throw ToolError.message("The server did not return a media file.")
        }
        try validateDirect(final)
        let mime = http.mimeType?.lowercased() ?? ""
        guard !playlistTypes.contains(mime) else {
            throw ToolError.message("Streaming playlists are unsupported. Provide a complete media file.")
        }
        guard mime.isEmpty || mime == "application/octet-stream" || mime.hasPrefix("video/") ||
              mime.hasPrefix("audio/") || mime.hasPrefix("image/") else {
            throw ToolError.message("The server returned \(mime) instead of media.")
        }
        return http
    }
    static func direct(_ u: URL) async throws -> MediaCollection {
        try validateDirect(u)
        var req = URLRequest(url: u, timeoutInterval: 15)
        req.httpMethod = "HEAD"
        let result = try? await URLSession.shared.data(for: req)
        let head = result?.1 as? HTTPURLResponse
        if let final = head?.url { try validateDirect(final) }
        var response: HTTPURLResponse?
        if let head, (200...299).contains(head.statusCode) { response = try validateMediaResponse(head) }
        let inferred = (response?.mimeType).flatMap { UTType(mimeType: $0)?.preferredFilenameExtension }
        let extensions = [response?.url?.pathExtension, u.pathExtension, inferred]
        guard let format = extensions.compactMap({ $0?.lowercased() }).first(where: mediaExtensions.contains) else {
            throw ToolError.message("Unknown media type. Use a direct media file or an authorized manifest.")
        }
        let mime = response?.mimeType?.lowercased() ?? ""
        let length = response?.expectedContentLength ?? -1
        let audio = mime.hasPrefix("audio/") || ["mp3","m4a","wav","aac","flac","ogg","opus"].contains(format)
        let name = u.deletingPathExtension().lastPathComponent.removingPercentEncoding ?? "Media"
        let v = MediaVariant(label: "Original", url: u, format: format, bytes: length > 0 ? length : nil, bitrateKbps: nil, height: nil, isAudio: audio)
        return MediaCollection(title: name, items: [MediaItem(title: name, author: nil, duration: nil, sourceURL: u, variants: [v])])
    }
    static func readManifest(_ data: Data) throws -> MediaCollection {
        guard data.count <= MetadataImport.limit else { throw ToolError.message("Manifest too large.") }
        let list = try JSONDecoder().decode(MediaCollection.self, from: data)
        guard !list.items.isEmpty, list.items.count <= 1000 else { throw ToolError.message("Manifest must contain 1–1000 items.") }
        for item in list.items {
            guard item.variants.count <= 30 else { throw ToolError.message("Too many variants.") }
            for v in item.variants {
                try validateDirect(v.url)
                guard mediaExtensions.contains(v.format.lowercased()) else { throw ToolError.message("Unsupported media extension.") }
            }
        }
        return list
    }

    private static func json(_ base: String, query: [URLQueryItem] = [], bearer: String? = nil) async throws -> [String: Any] {
        guard var c = URLComponents(string: base) else { throw ToolError.message("Invalid API endpoint.") }
        if !query.isEmpty { c.queryItems = query }
        guard let url = c.url else { throw ToolError.message("Invalid API parameters.") }
        var req = URLRequest(url: url, timeoutInterval: 20)
        if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, res) = try await URLSession.shared.data(for: req)
        guard let h = res as? HTTPURLResponse, (200..<300).contains(h.statusCode) else {
            let status = (res as? HTTPURLResponse).map { " (HTTP \($0.statusCode))" } ?? ""
            throw ToolError.message("Platform API access failed\(status). Check credentials, account access, and quota.")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ToolError.message("Invalid API response.") }
        return obj
    }

    static func youtube(_ url: URL, key: String) async throws -> MediaCollection {
        guard !key.isEmpty else { throw ToolError.message("Enter a YouTube Data API key in Settings for metadata only.") }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let playlist = query.first { $0.name == "list" }?.value
        let paths = url.pathComponents.filter { $0 != "/" }
        let video = query.first { $0.name == "v" }?.value ?? ((url.host == "youtu.be" || paths.first == "shorts") ? paths.last : nil)
        if let playlist {
            var items: [MediaItem] = []
            var token: String?
            repeat {
                var q = [URLQueryItem(name:"part",value:"snippet"), .init(name:"playlistId",value:playlist), .init(name:"maxResults",value:"50"), .init(name:"key",value:key)]
                if let token { q.append(.init(name:"pageToken",value:token)) }
                let obj = try await json("https://www.googleapis.com/youtube/v3/playlistItems", query:q)
                for row in obj["items"] as? [[String:Any]] ?? [] {
                    let s = row["snippet"] as? [String:Any] ?? [:]
                    let id = (s["resourceId"] as? [String:Any])?["videoId"] as? String
                    let link = id.flatMap { URL(string:"https://www.youtube.com/watch?v=" + $0) }
                    items.append(MediaItem(title:s["title"] as? String ?? "Video", author:s["videoOwnerChannelTitle"] as? String, duration:nil, sourceURL:link, variants:[]))
                }
                token = obj["nextPageToken"] as? String
            } while token != nil && items.count < 1000
            return MediaCollection(title:"YouTube playlist", items:items)
        } else if let video {
            let obj = try await json("https://www.googleapis.com/youtube/v3/videos", query:[.init(name:"part",value:"snippet"),.init(name:"id",value:video),.init(name:"key",value:key)])
            let row = (obj["items"] as? [[String:Any]])?.first
            guard let s = row?["snippet"] as? [String:Any] else { throw ToolError.message("Video unavailable.") }
            let title = s["title"] as? String ?? "YouTube video"
            return MediaCollection(title:title, items:[MediaItem(title:title,author:s["channelTitle"] as? String,duration:nil,sourceURL:url,variants:[])])
        }
        throw ToolError.message("Unsupported YouTube link.")
    }

    private static func spotifyTrack(_ obj: [String:Any]) -> MediaItem? {
        guard let title = obj["name"] as? String else { return nil }
        let artists = (obj["artists"] as? [[String:Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: ", ")
        let external = (obj["external_urls"] as? [String:Any])?["spotify"] as? String
        let ms = (obj["duration_ms"] as? NSNumber)?.doubleValue
        return MediaItem(title:title,author:artists,duration:ms.map { $0/1000 },sourceURL:external.flatMap { URL(string:$0) },variants:[])
    }
    static func spotify(_ url: URL, token: String) async throws -> MediaCollection {
        guard !token.isEmpty else { throw ToolError.message("Enter an authorized Spotify Web API access token in Settings. Metadata only.") }
        let parts = url.pathComponents.filter { $0 != "/" && !$0.hasPrefix("intl-") }
        guard parts.count >= 2, let kind = parts.dropLast().last,
              let id = parts.last, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              ["track","playlist","album"].contains(kind) else { throw ToolError.message("Unsupported Spotify link.") }
        let base = "https://api.spotify.com/v1/" + kind + "s/" + id
        let obj = try await json(base,bearer:token)
        if kind == "track" {
            guard let item = spotifyTrack(obj) else { throw ToolError.message("Spotify track metadata is unavailable.") }
            return MediaCollection(title: item.title, items: [item])
        }
        let title = obj["name"] as? String ?? "Spotify collection"
        var firstPage = (obj["items"] as? [String:Any]) ?? (obj["tracks"] as? [String:Any])
        if firstPage == nil, kind == "playlist" {
            firstPage = try await json(base + "/items", bearer: token)
        }
        guard var page = firstPage, page["items"] is [Any] else {
            throw ToolError.message("Spotify collection items are unavailable for this account or token.")
        }
        var items: [MediaItem] = []
        var pages = 0
        while pages < 30, items.count < 1000 {
            let rows = (page["items"] as? [Any]) ?? []
            for case let row as [String: Any] in rows {
                let track = (row["track"] as? [String:Any]) ?? (row["item"] as? [String:Any]) ?? row
                if let item = spotifyTrack(track) { items.append(item) }
            }
            let collectionPath = "/v1/\(kind)s/\(id)"
            guard let next = page["next"] as? String, let nextURL = URL(string: next),
                  nextURL.scheme == "https", nextURL.host == "api.spotify.com", nextURL.port == nil,
                  nextURL.user == nil, nextURL.password == nil,
                  [collectionPath + "/items", collectionPath + "/tracks"].contains(nextURL.path) else { break }
            guard pages < 29, items.count < 1000 else { break }
            page = try await json(next,bearer:token)
            pages += 1
        }
        return MediaCollection(title:title,items:Array(items.prefix(1000)))
    }

    static func analyze(_ url: URL, youtubeKey: String, spotifyToken: String) async throws -> MediaCollection {
        switch Platform.detect(url) {
        case .direct: return try await direct(url)
        case .youtube: return try await youtube(url,key:youtubeKey)
        case .spotify: return try await spotify(url,token:spotifyToken)
        case .instagram, .tiktok:
            let title = Platform.detect(url).title
            return MediaCollection(title:title,items:[MediaItem(title:title + " link",author:nil,duration:nil,sourceURL:url,variants:[])])
        case .platformMedia: throw ToolError.message("Platform delivery links are unsupported. Import an authorized local file.")
        case .invalid: throw ToolError.message("Use a valid HTTPS URL.")
        }
    }
}
