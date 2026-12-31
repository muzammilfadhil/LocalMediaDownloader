import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

struct FileLibraryView: View {
    @EnvironmentObject var manager: DownloadManager
    @State private var files: [URL] = []
    @State private var path = ""
    @State private var folderName = ""
    @State private var showCreate = false
    @State private var errorText: String?
    @State private var preview: PreviewFile?
    @State private var editing: URL?
    @State private var folderPicker = false
    @State private var copyFile: URL?
    @State private var moveFile: URL?
    @State private var showMove = false
    @State private var movePath = ""
    @State private var preset: String?
    @State private var converting = false
    @State private var selectedPresets: [String] = []
    @State private var showConvert = false
    var body: some View {
        List {
            if !path.isEmpty {
                Button { path = path.split(separator:"/").dropLast().joined(separator:"/") } label: { Label("Parent folder",systemImage:"chevron.up") }
            }
            let root = path.isEmpty ? Storage.documents : Storage.documents.appendingPathComponent(path,isDirectory:true)
            let dirs = ((try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey],options:[.skipsHiddenFiles])) ?? []).filter {
                (try? $0.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true
            }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            Section(path.isEmpty ? "Local storage" : path) {
                ForEach(dirs,id:\.self) { dir in Button { path = Storage.relative(dir) } label: { Label(dir.lastPathComponent,systemImage:"folder.fill") } }
                let here = files.filter { $0.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path }
                if dirs.isEmpty && here.isEmpty { Text("This folder is empty.").foregroundStyle(.secondary) }
                ForEach(here,id:\.self) { file in
                    HStack {
                        Button { preview = PreviewFile(url:file,temporary:false) } label: {
                            VStack(alignment:.leading) {
                                Text(file.lastPathComponent).lineLimit(2)
                                let s = (try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize).map { Int64($0) }
                                Text(sizeText(s)).font(.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain)
                        Spacer()
                        Menu {
                            ShareLink(item:file) { Label("Share / Save to Files",systemImage:"square.and.arrow.up") }
                            Button("Copy to external folder") { copyFile = file; folderPicker = true }
                            Button("Move to another app folder") { moveFile = file; movePath = path; showMove = true }
                            Button("Convert video / audio") {
                                editing = file
                                Task { selectedPresets = await MediaTools.presets(file); if selectedPresets.isEmpty { errorText = "No compatible conversion presets." } else { preset = selectedPresets.first; showConvert = true } }
                            }
                            Button("Delete",role:.destructive) { do { try FileManager.default.removeItem(at:file); manager.refreshFiles() } catch { errorText = error.localizedDescription } }
                        } label: { Image(systemName:"ellipsis.circle").font(.title3) }
                    }
                }
            }
            if converting { ProgressView("Converting locally…") }
        }
        .navigationTitle("Files")
        .toolbar {
            ToolbarItem(placement:.primaryAction) {
                Button { folderName = ""; showCreate = true } label: { Image(systemName:"folder.badge.plus") }.accessibilityLabel("New folder")
            }
        }
        .onAppear { reload() }
        .onChange(of:manager.fileRevision) { _ in reload() }
        .sheet(item:$preview) { PreviewView(file:$0) }
        .alert("New folder",isPresented:$showCreate) {
            TextField("Folder name",text:$folderName)
            Button("Create") {
                do { _ = try Storage.folderURL((path.isEmpty ? "" : path + "/") + folderName); reload() }
                catch { errorText = error.localizedDescription }
            }
            Button("Cancel",role:.cancel) {}
        }
        .alert("Move file",isPresented:$showMove) {
            TextField("Relative destination folder",text:$movePath)
            Button("Move") {
                guard let file = moveFile else { return }
                do {
                    let dir = try Storage.folderURL(movePath)
                    if dir.standardizedFileURL.path != file.deletingLastPathComponent().standardizedFileURL.path {
                        let out = Storage.uniqueFile(in:dir,title:file.deletingPathExtension().lastPathComponent,ext:file.pathExtension)
                        try FileManager.default.moveItem(at:file,to:out)
                    }
                    manager.refreshFiles()
                } catch { errorText = error.localizedDescription }
            }
            Button("Cancel",role:.cancel) {}
        }
        .confirmationDialog("Convert media",isPresented:$showConvert,titleVisibility:.visible) {
            ForEach(selectedPresets,id:\.self) { p in Button(presetName(p)) { export(p) } }
        } message: { Text("Creates a new file in the same app folder. Output depends on source compatibility; no MP3 encoder is bundled.") }
        .fileImporter(isPresented:$folderPicker,allowedContentTypes:[.folder],allowsMultipleSelection:false) { result in
            do {
                guard let file = copyFile, let folder = try result.get().first else { return }
                let access = folder.startAccessingSecurityScopedResource()
                defer { if access { folder.stopAccessingSecurityScopedResource() } }
                let out = Storage.uniqueFile(in:folder,title:file.deletingPathExtension().lastPathComponent,ext:file.pathExtension)
                try FileManager.default.copyItem(at:file,to:out)
            } catch { errorText = error.localizedDescription }
        }
        .alert("File error",isPresented:Binding(get:{ errorText != nil },set:{ if !$0 { errorText = nil } })) { Button("OK",role:.cancel) { errorText = nil } } message: { Text(errorText ?? "") }
    }
    private func reload() { files = Storage.files() }
    private func presetName(_ p: String) -> String {
        switch p {
        case AVAssetExportPreset1920x1080: return "MP4 · 1080p preset"
        case AVAssetExportPreset1280x720: return "MP4 · 720p preset"
        case AVAssetExportPreset640x480: return "MP4 · 480p preset"
        default: return "M4A · Audio only"
        }
    }
    private func export(_ p: String) {
        guard let file = editing else { return }
        converting = true
        Task {
            defer { converting = false }
            do { _ = try await MediaTools.export(file,preset:p,directory:path.isEmpty ? "Downloads" : path); manager.refreshFiles() }
            catch { errorText = error.localizedDescription }
        }
    }
}
