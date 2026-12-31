import Foundation
import AVFoundation

enum MediaTools {
    static func preview(_ variant: MediaVariant) async throws -> URL {
        try Provider.validateDirect(variant.url)
        let (temp, response) = try await URLSession.shared.download(from:variant.url)
        defer { try? FileManager.default.removeItem(at:temp) }
        guard let r = response as? HTTPURLResponse, (200...299).contains(r.statusCode),
              let url = r.url, Platform.detect(url) == .direct else { throw ToolError.message("Preview unavailable.") }
        let mime = r.mimeType?.lowercased() ?? ""
        guard mime.hasPrefix("video/") || mime.hasPrefix("audio/") || mime.hasPrefix("image/") || mime == "application/octet-stream" else {
            throw ToolError.message("Preview is not a media file.")
        }
        let u = Storage.previews.appendingPathComponent(UUID().uuidString).appendingPathExtension(variant.format)
        try FileManager.default.moveItem(at:temp,to:u)
        return u
    }
    static func presets(_ url: URL) async -> [String] {
        let compatible = AVAssetExportSession.exportPresets(compatibleWith: AVURLAsset(url:url))
        return [AVAssetExportPreset1920x1080,AVAssetExportPreset1280x720,AVAssetExportPreset640x480,AVAssetExportPresetAppleM4A].filter { compatible.contains($0) }
    }
    static func export(_ url: URL, preset: String, directory: String) async throws -> URL {
        let audio = preset == AVAssetExportPresetAppleM4A
        let asset = AVURLAsset(url:url)
        let compatible = AVAssetExportSession.exportPresets(compatibleWith:asset)
        guard compatible.contains(preset), let exporter = AVAssetExportSession(asset:asset,presetName:preset) else { throw ToolError.message("Source cannot be exported using this preset.") }
        let type: AVFileType = audio ? .m4a : .mp4
        guard exporter.supportedFileTypes.contains(type) else { throw ToolError.message("Output format unavailable.") }
        let folder = try Storage.folderURL(directory)
        let destination = Storage.uniqueFile(in:folder,title:url.deletingPathExtension().lastPathComponent,ext:audio ? "m4a" : "mp4")
        exporter.outputURL = destination
        exporter.outputFileType = type
        exporter.shouldOptimizeForNetworkUse = !audio
        await withCheckedContinuation { (continuation: CheckedContinuation<Void,Never>) in
            exporter.exportAsynchronously { continuation.resume() }
        }
        guard exporter.status == .completed else {
            try? FileManager.default.removeItem(at:destination)
            throw exporter.error ?? ToolError.message("Conversion failed.")
        }
        return destination
    }
}
