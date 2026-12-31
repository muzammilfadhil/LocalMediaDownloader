import Foundation
import SwiftUI

@MainActor
final class DownloadManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DownloadManager()
    @Published private(set) var jobs: [DownloadJob] = []
    @Published private(set) var fileRevision = 0
    var backgroundCompletion: (() -> Void)?
    private let db = Storage.support.appendingPathComponent("jobs.json")
    private let activeLimit = 2
    private var tasks: [UUID: URLSessionDownloadTask] = [:]
    private var restored = false
    private var pausing = Set<UUID>()
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: "me.mudil.medialocaldownloader.transfers")
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.httpMaximumConnectionsPerHost = 2
        config.timeoutIntervalForResource = 60 * 60 * 24
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private override init() {
        super.init()
        if let data = try? Data(contentsOf: db),
           let saved = try? JSONDecoder().decode([DownloadJob].self, from: data) { jobs = saved }
        session.getAllTasks { [weak self] all in
            Task { @MainActor in
                guard let self else { return }
                for case let task as URLSessionDownloadTask in all {
                    if let id = task.taskDescription.flatMap(UUID.init(uuidString:)), self.jobs.contains(where: { $0.id == id && $0.state == .downloading }) {
                        self.tasks[id] = task
                    } else { task.cancel() }
                }
                for index in self.jobs.indices where self.jobs[index].state == .downloading && self.tasks[self.jobs[index].id] == nil {
                    self.jobs[index].state = .queued
                }
                self.restored = true
                self.save()
                self.pump()
            }
        }
    }
    private func save() {
        if let data = try? JSONEncoder().encode(jobs) { try? data.write(to: db, options: .atomic) }
    }
    private func idx(_ id: UUID) -> Int? { jobs.firstIndex { $0.id == id } }
    private func resumeFile(_ id: UUID) -> URL { Storage.support.appendingPathComponent("\(id).resume") }

    func enqueue(item: MediaItem, variant: MediaVariant, folder: String) {
        guard (try? Provider.validateDirect(variant.url)) != nil, Provider.mediaExtensions.contains(variant.format.lowercased()) else { return }
        let dest = Storage.safeFolder(folder)
        if jobs.contains(where: { $0.variant.url == variant.url && $0.folder == dest && [.queued,.downloading,.paused,.finished].contains($0.state) && ($0.state != .finished || $0.relativeFile.map { FileManager.default.fileExists(atPath: Storage.documents.appendingPathComponent($0).path) } == true) }) { return }
        jobs.append(DownloadJob(title:item.title,variant:variant,folder:dest,estimate:variant.estimatedSize(duration:item.duration)))
        save()
        pump()
    }
    private func pump() {
        guard restored else { return }
        while tasks.count + pausing.count < activeLimit, let i = jobs.firstIndex(where: { $0.state == .queued }) {
            let job = jobs[i]
            let task: URLSessionDownloadTask
            if let data = try? Data(contentsOf: resumeFile(job.id)) {
                task = session.downloadTask(withResumeData: data)
                try? FileManager.default.removeItem(at: resumeFile(job.id))
            } else {
                task = session.downloadTask(with: job.variant.url)
                jobs[i].received = 0
            }
            task.taskDescription = job.id.uuidString
            tasks[job.id] = task
            jobs[i].state = .downloading
            jobs[i].error = nil
            save()
            task.resume()
        }
    }
    func pause(_ id: UUID) {
        guard let i = idx(id), let task = tasks.removeValue(forKey:id) else { return }
        pausing.insert(id)
        jobs[i].state = .paused
        save()
        task.cancel(byProducingResumeData: { [weak self] data in
            Task { @MainActor in
                guard let self else { return }
                if let data, let i = self.idx(id), self.jobs[i].state == .paused { try? data.write(to:self.resumeFile(id),options:.atomic) }
                self.pausing.remove(id)
                self.pump()
            }
        })
    }
    func retry(_ id: UUID) {
        guard let i = idx(id), [.failed,.paused,.canceled].contains(jobs[i].state), !pausing.contains(id) else { return }
        jobs[i].state = .queued; jobs[i].error = nil
        save(); pump()
    }
    func cancel(_ id: UUID) {
        guard let i = idx(id), jobs[i].state != .finished else { return }
        jobs[i].state = .canceled
        tasks.removeValue(forKey:id)?.cancel()
        try? FileManager.default.removeItem(at:resumeFile(id))
        save(); pump()
    }
    func clearHistory() {
        jobs.removeAll { [.finished,.failed,.canceled].contains($0.state) }
        save()
    }
    func refreshFiles() { fileRevision += 1 }
    private func failed(_ id: UUID, message: String) {
        guard let i = idx(id), jobs[i].state == .downloading else { return }
        tasks.removeValue(forKey:id)
        jobs[i].state = .failed; jobs[i].error = message
        save(); pump()
    }
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        Task { @MainActor in
            guard let i = self.idx(id), self.jobs[i].state == .downloading else { return }
            self.jobs[i].received = totalBytesWritten
            self.jobs[i].total = totalBytesExpectedToWrite
        }
    }
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        // The URLSession-provided temporary location is valid only during this callback.
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            guard let response = downloadTask.response as? HTTPURLResponse, (200...299).contains(response.statusCode),
                  let final = response.url, Platform.detect(final) == .direct else {
                throw ToolError.message("The server did not return an authorized direct file.")
            }
            let mime = response.mimeType?.lowercased() ?? ""
            guard mime.hasPrefix("video/") || mime.hasPrefix("audio/") || mime.hasPrefix("image/") || mime == "application/octet-stream" || mime.isEmpty else {
                throw ToolError.message("Unexpected response format: " + mime)
            }
            try FileManager.default.moveItem(at:location,to:staged)
            Task { @MainActor in
                defer { try? FileManager.default.removeItem(at:staged) }
                guard let i = self.idx(id), self.jobs[i].state == .downloading else { return }
                do {
                    let folder = try Storage.folderURL(self.jobs[i].folder)
                    let destination = Storage.uniqueFile(in:folder,title:self.jobs[i].title,ext:self.jobs[i].variant.format)
                    try FileManager.default.moveItem(at:staged,to:destination)
                    self.jobs[i].relativeFile = Storage.relative(destination)
                    let count = (try? destination.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0
                    self.jobs[i].received = Int64(count); self.jobs[i].total = Int64(count)
                    self.jobs[i].state = .finished
                    self.tasks.removeValue(forKey:id)
                    self.save(); self.refreshFiles(); self.pump()
                } catch { self.failed(id,message:error.localizedDescription) }
            }
        } catch {
            Task { @MainActor in self.failed(id,message:error.localizedDescription) }
        }
    }
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let id = task.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        let message = error.localizedDescription
        Task { @MainActor in self.failed(id,message:message) }
    }
    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            self.backgroundCompletion?()
            self.backgroundCompletion = nil
        }
    }
}
