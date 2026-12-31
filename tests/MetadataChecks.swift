import Foundation

struct CheckFailure: Error {
    let message: String
}

@main
enum MetadataChecks {
    static func main() throws {
        let youtube = try parse("""
            {"_type":"playlist","extractor":"youtube:tab","title":"Field recordings","entries":[
              {"title":"Wind","channel":"Test","duration":60,"webpage_url":"https://www.youtube.com/watch?v=example",
               "formats":[{"url":"https://example.invalid/explicitly-ignored.mp4"}]}, null,
              {"title":"Rain","webpage_url":"https://r1.googlevideo.com/file.mp4"}
            ]}
            """)
        try check(youtube.items.count == 2 && youtube.title == "Field recordings", "yt-dlp playlist")
        try check(youtube.items[0].duration == 60 && youtube.items[0].sourceURL?.host == "www.youtube.com", "yt-dlp page metadata")
        try check(youtube.items[1].sourceURL == nil, "yt-dlp delivery URL ignored")
        let spotDL = try parse("""
            [{"song_id":"Test123","name":"Local track","artists":["A","B"],"duration":120,
              "url":"https://open.spotify.com/track/Test123","download_url":"https://example.invalid/audio.mp3"}]
            """)
        try check(spotDL.items.first?.author == "A, B", "spotDL artists")
        try check(spotDL.items.first?.sourceURL?.path == "/track/Test123", "spotDL canonical source")
        let instagram = try parse("""
            {"instaloader":{"node_type":"Post"},"node":{"shortcode":"AbC_12","video_url":"https://example.invalid/a.mp4",
            "owner":{"username":"tester"},"edge_media_to_caption":{"edges":[{"node":{"text":"Local caption"}}]}}}
            """)
        try check(instagram.items.first?.title == "Local caption", "Instaloader caption")
        try check(instagram.items.first?.sourceURL?.lastPathComponent == "AbC_12", "Instaloader canonical source")
        let tiktok = try parse("""
            {"status":"success","result":{"itemList":[{"id":"42","desc":"Clip","author":{"uniqueId":"tester"},
            "video":{"duration":30,"downloadAddr":["https://example.invalid/a.mp4"]}}]}}
            """)
        try check(tiktok.items.first?.sourceURL?.path == "/@tester/video/42", "TikTok canonical source")
        try check(tiktok.items.first?.duration == 30, "TikTok duration")
        try check([youtube, spotDL, instagram, tiktok].flatMap(\.items).allSatisfy { $0.variants.isEmpty }, "Metadata cannot enqueue media")
        try expectFailure { _ = try parse("""
            {"instaloader":{"node_type":"Profile"},"node":{}}
            """) }
        try expectFailure { _ = try MetadataImport.parse(Data(repeating: 0, count: MetadataImport.limit + 1)) }

        let manifest = try MetadataImport.read(URL(fileURLWithPath: "examples/authorized-playlist.json"))
        try check(manifest.items.first?.variants.count == 3, "Existing manifest still supports quality and preview")
        if let item = manifest.items.first, let video = item.variants.first(where: { $0.height == 720 }) {
            try check(video.estimatedSize(duration: item.duration) == 13_500_000, "Rust size estimate")
            try check(video.qualityDescription.contains("1800 kbps"), "Quality description includes bitrate")
        } else {
            throw CheckFailure(message: "Manifest 720p variant missing")
        }
        let media = try url("https://example.invalid/file.mp4")
        try Provider.validateDirect(media)
        try expectFailure { try Provider.validateDirect(try url("https://r1.googlevideo.com./file.mp4")) }
        try expectFailure { try Provider.validateDirect(try url("https://example.invalid/file.m3u8")) }
        try Provider.validateMediaResponse(response(media, type: "video/mp4"))
        try expectFailure { try Provider.validateMediaResponse(response(media, type: "audio/mpegurl")) }
        try expectFailure { try Provider.validateMediaResponse(response(media, type: "text/html")) }
        try expectFailure { try Provider.validateMediaResponse(response(media, type: "video/mp4", status: 403)) }
        print("Metadata import, variant, and media response checks passed.")
    }

    static func parse(_ json: String) throws -> MediaCollection {
        try MetadataImport.parse(Data(json.utf8))
    }

    static func url(_ value: String) throws -> URL {
        guard let url = URL(string: value) else { throw CheckFailure(message: "Invalid test URL: \(value)") }
        return url
    }

    static func response(_ url: URL, type: String, status: Int = 200) -> HTTPURLResponse? {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])
    }

    static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw CheckFailure(message: message) }
    }

    static func expectFailure(_ operation: () throws -> Void) throws {
        do { try operation() } catch { return }
        throw CheckFailure(message: "Expected input to be rejected")
    }
}
