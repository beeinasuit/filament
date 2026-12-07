import Foundation

/// Syncs the library through an iCloud Drive file in the app's own iCloud container.
/// Changes from every device are merged (see `SnapshotMerge`), so edits on two devices don't clobber each other.
/// Needs the iCloud capability (container `iCloud.com.beeinasuit.spoolrack`) and a signed-in iCloud account.
@MainActor @Observable
final class CloudSync {
    var status = "Off"
    var lastSync: Date?
    /// Called on the main actor with the snapshot found in iCloud.
    var onRemote: ((Snapshot) -> Void)?

    static let enabledKey = "icloudSync"
    static let fileName = "spoolrack-sync.json"

    private var fileURL: URL?
    private var query: NSMetadataQuery?
    private var observers: [NSObjectProtocol] = []
    private var pushTask: Task<Void, Never>?
    private let io = DispatchQueue(label: "spoolrack.icloud.io")

    var isRunning: Bool { fileURL != nil }

    func start() {
        guard fileURL == nil else { return }
        status = "Connecting…"
        let io = self.io
        io.async {
            // Must not run on the main thread: this can block while iCloud sets up the container.
            let base = FileManager.default.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents", isDirectory: true)
            if let base { try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true) }
            Task { @MainActor in
                guard let base else {
                    self.status = "iCloud isn't available. Sign in to iCloud and turn it on for Spoolrack."
                    return
                }
                self.fileURL = base.appendingPathComponent(Self.fileName)
                self.watch()
                self.pullNow()
            }
        }
    }

    func stop() {
        query?.stop(); query = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = []
        pushTask?.cancel(); fileURL = nil
        status = "Off"
    }

    /// Writes this device's snapshot to iCloud (after a short pause, so a burst of edits is one write).
    func push(_ snapshot: Snapshot) {
        guard let url = fileURL else { return }
        pushTask?.cancel()
        pushTask = Task { [io] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, let data = try? Store.encoder.encode(snapshot) else { return }
            io.async {
                var err: NSError?
                NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &err) { u in
                    try? data.write(to: u, options: .atomic)
                }
                Task { @MainActor in
                    if let err { self.status = "Couldn't write to iCloud: \(err.localizedDescription)" }
                    else { self.lastSync = Date(); self.status = "Synced" }
                }
            }
        }
    }

    func pullNow() {
        guard let url = fileURL else { return }
        io.async {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            var err: NSError?
            var snap: Snapshot?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &err) { u in
                if let d = try? Data(contentsOf: u) { snap = try? Store.decoder.decode(Snapshot.self, from: d) }
            }
            Task { @MainActor in
                if let snap { self.onRemote?(snap) }
                self.lastSync = Date()
                self.status = "Synced"
            }
        }
    }

    private func watch() {
        let q = NSMetadataQuery()
        q.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        q.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, Self.fileName)
        for name in [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: q, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.pullNow() }
            })
        }
        q.start()
        query = q
    }
}
