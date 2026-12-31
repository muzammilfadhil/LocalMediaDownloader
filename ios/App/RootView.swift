import SwiftUI
import AVKit
import UniformTypeIdentifiers
import UIKit

final class SettingsModel: ObservableObject {
    @Published var youtubeKey = ""
    @Published var spotifyToken = ""
}

struct PreviewFile: Identifiable {
    let id = UUID()
    let url: URL
    let temporary: Bool
}

struct RootView: View {
    @StateObject private var settings = SettingsModel()
    var body: some View {
        TabView {
            NavigationStack { AnalyzeView(settings:settings) }.tabItem { Label("Download",systemImage:"arrow.down.circle") }
            NavigationStack { QueueView() }.tabItem { Label("Queue",systemImage:"list.bullet.rectangle") }
            NavigationStack { FileLibraryView() }.tabItem { Label("Files",systemImage:"folder") }
            NavigationStack { SettingsView(settings:settings) }.tabItem { Label("Settings",systemImage:"gearshape") }
        }
        .tint(Color(red:0.10,green:0.48,blue:0.43))
    }
}

struct AnalyzeView: View {
    private static let importTypes: [UTType] = [.json, .movie, .video, .audio, .image] +
        ["spotdl", "xz"].compactMap { UTType(filenameExtension: $0) }
    @ObservedObject var settings: SettingsModel
    @EnvironmentObject var manager: DownloadManager
    @AppStorage("defaultFolder") private var defaultFolder = "Downloads"
    @State private var link = ""
    @State private var busy = false
    @State private var collection: MediaCollection?
    @State private var errorText: String?
    @State private var importing = false
    @State private var selected = Set<UUID>()
    @State private var choices: [UUID:UUID] = [:]
    @State private var mode: FolderMode = .general
    @State private var customFolder = ""
    @State private var permitted = false
    @State private var previewFile: PreviewFile?
    @State private var previewLoading = false
    @State private var status = ""
    var folder: String {
        switch mode {
        case .general: return Storage.safeFolder(defaultFolder)
        case .collection: return Storage.safeFolder(defaultFolder + "/" + Storage.component(collection?.title ?? "Collection"))
        case .custom: return Storage.safeFolder(customFolder)
        }
    }
    var body: some View {
        List {
            Section {
                TextField("Paste an HTTPS media link",text:$link)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled(true)
                HStack {
                    Button { link = UIPasteboard.general.string ?? "" } label: { Label("Paste",systemImage:"doc.on.clipboard") }
                    Spacer()
                    Button { analyze() } label: { if busy { ProgressView() } else { Text("Analyze").fontWeight(.semibold) } }.disabled(busy || link.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
                Button { importing = true } label: { Label("Import media or collection",systemImage:"square.and.arrow.down") }
            } header: { Text("Media source") } footer: { Text("Use an authorized HTTPS media file or import local media, a JSON manifest, or a metadata export.") }
            if let list = collection {
                Section {
                    HStack {
                        Text(list.title).font(.headline)
                        Spacer()
                        Text("\(list.items.count) items").foregroundStyle(.secondary).font(.caption)
                    }
                    if list.items.contains(where: { $0.variants.contains { $0.isPreview != true } }) {
                        HStack {
                            Button("Select all") { selected = Set(list.items.filter { !$0.variants.filter { $0.isPreview != true }.isEmpty }.map(\.id)) }
                            Spacer()
                            Button("Clear selection") { selected.removeAll() }
                        }
                    }
                    ForEach(list.items) { item in
                        VStack(alignment:.leading,spacing:8) {
                            HStack(alignment:.top) {
                                if !item.variants.filter({ $0.isPreview != true }).isEmpty {
                                    Button { if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) } } label: {
                                        Image(systemName:selected.contains(item.id) ? "checkmark.circle.fill" : "circle").font(.title3)
                                    }.buttonStyle(.plain)
                                }
                                VStack(alignment:.leading,spacing:3) {
                                    Text(item.title).fontWeight(.medium)
                                    if let author = item.author { Text(author).font(.caption).foregroundStyle(.secondary) }
                                    if let duration = item.duration { Text("\(Int(duration.isFinite && duration >= 0 && duration < 1e9 ? duration : 0)) sec").font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                            let variants = item.variants.filter { $0.isPreview != true }
                            if !variants.isEmpty {
                                Picker("Quality / format",selection:Binding(get:{ choices[item.id] ?? variants[0].id },set:{ choices[item.id] = $0 })) {
                                    ForEach(variants) { v in Text("\(v.qualityDescription) · \(sizeText(v.estimatedSize(duration:item.duration)))").tag(v.id) }
                                }
                            } else {
                                Text(item.variants.isEmpty ? "Metadata only. Import authorized media to save a file." : "Preview only. No permanent variant supplied.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            HStack {
                                if let preview = previewVariant(item) {
                                    Button("Temporary preview") { makePreview(preview) }.buttonStyle(.borderless).disabled(!permitted || previewLoading)
                                }
                                if let u = item.sourceURL, ![.invalid, .platformMedia].contains(Platform.detect(u)) {
                                    Link("Open source",destination:u).font(.caption)
                                }
                            }
                        }.padding(.vertical,3)
                    }
                } header: { Text("Media") }
                if list.items.contains(where:{ !$0.variants.isEmpty }) {
                    Section("Save location") {
                        Picker("Organization", selection:$mode) { ForEach(FolderMode.allCases) { Text($0.rawValue).tag($0) } }
                        if mode == .custom { TextField("e.g. Music/2026",text:$customFolder).textInputAutocapitalization(.words) }
                        Label(folder,systemImage:"folder").font(.caption)
                        Toggle("I have permission to download these files",isOn:$permitted)
                        HStack { Text("Estimated total"); Spacer(); Text(totalText(list)).foregroundStyle(.secondary) }
                        Button {
                            for item in list.items where selected.contains(item.id) {
                                if let variant = chosen(item) { manager.enqueue(item:item,variant:variant,folder:folder) }
                            }
                            status = "Selected items submitted to queue. Existing duplicates skipped."
                        } label: { Label("Queue \(selected.count) selected",systemImage:"arrow.down.to.line").fontWeight(.semibold) }
                        .disabled(selected.isEmpty || !permitted)
                        if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            if previewLoading { Section { ProgressView("Preparing preview…") } }
        }
        .navigationTitle("Local Downloader")
        .fileImporter(isPresented:$importing,allowedContentTypes:Self.importTypes,allowsMultipleSelection:false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if ["json", "spotdl", "xz"].contains(url.pathExtension.lowercased()) {
                    apply(try MetadataImport.read(url))
                } else {
                    let target = try Storage.folderURL(defaultFolder)
                    let out = Storage.uniqueFile(in:target,title:url.deletingPathExtension().lastPathComponent,ext:url.pathExtension)
                    try FileManager.default.copyItem(at:url,to:out)
                    manager.refreshFiles()
                    status = "Imported: " + Storage.relative(out)
                    previewFile = PreviewFile(url:out,temporary:false)
                }
            } catch { errorText = error.localizedDescription }
        }
        .sheet(item:$previewFile) { file in PreviewView(file:file) }
        .alert("Media error",isPresented:Binding(get:{ errorText != nil },set:{ if !$0 { errorText = nil } })) { Button("OK",role:.cancel) { errorText = nil } } message: { Text(errorText ?? "") }
    }
    private func apply(_ list: MediaCollection) {
        collection = list; permitted = false; status = ""
        selected = Set(list.items.filter { $0.variants.contains { $0.isPreview != true } }.map(\.id))
        choices = [:]
        for item in list.items {
            if let variant = item.variants.first(where:{ $0.isPreview != true }) { choices[item.id] = variant.id }
        }
        mode = list.items.count > 1 ? .collection : .general
    }
    private func analyze() {
        guard let url = URL(string:link.trimmingCharacters(in:.whitespacesAndNewlines)), Platform.detect(url) != .invalid else { errorText = "Enter a valid HTTPS link."; return }
        busy = true; collection = nil; selected = []; choices = [:]
        Task {
            defer { busy = false }
            do { apply(try await Provider.analyze(url,youtubeKey:settings.youtubeKey,spotifyToken:settings.spotifyToken)) }
            catch { errorText = error.localizedDescription }
        }
    }
    private func chosen(_ item: MediaItem) -> MediaVariant? {
        item.variants.first { $0.id == choices[item.id] && $0.isPreview != true } ?? item.variants.first { $0.isPreview != true }
    }
    private func previewVariant(_ item: MediaItem) -> MediaVariant? {
        // Never fetch a full-resolution-only item implicitly for preview.
        item.variants.first { $0.isPreview == true } ??
        item.variants.filter { ($0.height ?? 99999) <= 360 || ($0.isAudio && ($0.bitrateKbps ?? 99999) <= 64) }.min { ($0.estimatedSize(duration:item.duration) ?? Int64.max) < ($1.estimatedSize(duration:item.duration) ?? Int64.max) }
    }
    private func makePreview(_ v: MediaVariant) {
        previewLoading = true
        Task {
            defer { previewLoading = false }
            do { previewFile = PreviewFile(url:try await MediaTools.preview(v),temporary:true) }
            catch { errorText = error.localizedDescription }
        }
    }
    private func totalText(_ list: MediaCollection) -> String {
        let estimates = list.items.filter { selected.contains($0.id) }.compactMap { item in chosen(item)?.estimatedSize(duration:item.duration) }
        let total = estimates.reduce(Int64(0)) { a,b in a > Int64.max - b ? Int64.max : a + b }
        return sizeText(total) + (estimates.count < selected.count ? " + unknown" : "")
    }
}

struct QueueView: View {
    @EnvironmentObject var manager: DownloadManager
    var body: some View {
        List {
            if manager.jobs.isEmpty { Text("No downloads yet.").foregroundStyle(.secondary) }
            ForEach(manager.jobs) { job in
                VStack(alignment:.leading,spacing:7) {
                    Text(job.title).font(.headline)
                    Text("\(job.state.rawValue.capitalized) · \(job.variant.label) · \(job.folder)").font(.caption).foregroundStyle(.secondary)
                    if job.state == .downloading {
                        if job.total > 0 { ProgressView(value:min(1,Double(job.received)/Double(job.total))) } else { ProgressView() }
                        Text("\(sizeText(job.received)) / \(sizeText(job.total > 0 ? job.total : job.estimate))").font(.caption)
                    }
                    if let error = job.error { Text(error).font(.caption).foregroundStyle(.red) }
                    HStack {
                        if job.state == .downloading { Button("Pause") { manager.pause(job.id) }.buttonStyle(.borderless) }
                        if [.paused,.failed,.canceled].contains(job.state) { Button("Resume / Retry") { manager.retry(job.id) }.buttonStyle(.borderless) }
                        if [.queued,.downloading,.paused,.failed].contains(job.state) { Button("Cancel",role:.destructive) { manager.cancel(job.id) }.buttonStyle(.borderless) }
                    }
                }
            }
        }.navigationTitle("Queue")
            .toolbar { Button("Clear history") { manager.clearHistory() } }
    }
}

struct PreviewView: View {
    let file: PreviewFile
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if ["jpg","jpeg","png","heic","gif"].contains(file.url.pathExtension.lowercased()), let image = UIImage(contentsOfFile:file.url.path) {
                    Image(uiImage:image).resizable().scaledToFit()
                } else if let player {
                    VideoPlayer(player:player).frame(minHeight:240)
                } else { ProgressView() }
            }
            .navigationTitle(file.temporary ? "Temporary preview" : file.url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { player = AVPlayer(url:file.url); player?.play() }
            .onDisappear { player?.pause(); player = nil; if file.temporary { try? FileManager.default.removeItem(at:file.url) } }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: SettingsModel
    @AppStorage("defaultFolder") private var defaultFolder = "Downloads"
    var body: some View {
        Form {
            Section("Storage") {
                TextField("Default folder",text:$defaultFolder)
                Text("Examples: Downloads, Music/Albums, Video/Reels. Access saved files in Files → On My iPhone → Local Media Downloader - Mudil.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Optional metadata credentials") {
                SecureField("YouTube Data API key",text:$settings.youtubeKey)
                SecureField("Spotify authorized access token",text:$settings.spotifyToken)
                Text("Session-only credentials, not saved. APIs supply metadata, not downloadable music or video.").font(.caption).foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("App", value: "Local Media Downloader - Mudil")
                LabeledContent("Version", value: "0.1.0")
                LabeledContent("Engine", value: "Rust + SwiftUI")
                Text("No ads, telemetry, remote downloader, or personal backend. Internet is required for source URLs.")
            }
        }.navigationTitle("Settings")
    }
}
