import Foundation

enum Storage {
    static let fm = FileManager.default
    static var documents: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var support: URL {
        let u = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var previews: URL {
        let u = fm.temporaryDirectory.appendingPathComponent("MudloPreview", isDirectory: true)
        try? fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func component(_ raw: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let clean = raw.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return clean.isEmpty ? "Untitled" : String(clean.prefix(100))
    }
    static func safeFolder(_ raw: String) -> String {
        let parts = raw.split(separator: "/").filter { $0 != "." && $0 != ".." }
        return parts.isEmpty ? "Downloads" : parts.prefix(8).map { component(String($0)) }.joined(separator: "/")
    }
    static func folderURL(_ raw: String) throws -> URL {
        let u = documents.appendingPathComponent(safeFolder(raw), isDirectory: true)
        try fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func uniqueFile(in directory: URL, title: String, ext: String) -> URL {
        let name = component(title)
        let suffix = component(ext).lowercased()
        var url = directory.appendingPathComponent(name).appendingPathExtension(suffix)
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(name) (\(n))").appendingPathExtension(suffix)
            n += 1
        }
        return url
    }
    static func relative(_ url: URL) -> String {
        let path = url.standardizedFileURL.path
        let prefix = documents.standardizedFileURL.path + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : url.lastPathComponent
    }
    static func files() -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let iter = fm.enumerator(at: documents, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [] }
        return iter.compactMap { $0 as? URL }.filter {
            (try? $0.resourceValues(forKeys: Set(keys)).isRegularFile) == true
        }.sorted { relative($0).localizedStandardCompare(relative($1)) == .orderedAscending }
    }
    static func prunePreviews() { try? fm.removeItem(at: previews) }
}
