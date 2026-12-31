import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        Task { @MainActor in DownloadManager.shared.backgroundCompletion = completionHandler }
    }
}

@main
@MainActor
struct MudloApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var downloads = DownloadManager.shared
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(downloads)
                .task { _ = try? Storage.folderURL("Downloads"); Storage.prunePreviews() }
        }
    }
}
