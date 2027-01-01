import Foundation

final class SnapshotStore {
    static let baselineID = "baseline_1598"

    private let fm = FileManager.default
    private let rootDir: URL
    private let metadataURL: URL

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.rootDir = appSupport.appendingPathComponent("Snapshots", isDirectory: true)
        self.metadataURL = rootDir.appendingPathComponent("snapshots.json")
        try? fm.createDirectory(at: rootDir, withIntermediateDirectories: true)
    }

    func loadSnapshots(language: AppLanguage, baselineBytes: Int64, baselineCount: Int) -> [WebSnapshot] {
        var list: [WebSnapshot] = []
        if let data = try? Data(contentsOf: metadataURL),
           let decoded = try? JSONDecoder().decode([WebSnapshot].self, from: data) {
            list = decoded.filter { !$0.isBaseline }
        }
        let baselineLabel = L10n.string("snapshot_baseline_label", language)
        let baseline = WebSnapshot(
            id: Self.baselineID,
            label: baselineLabel,
            createdAt: 0,
            fileCount: baselineCount,
            sizeBytes: baselineBytes,
            isBaseline: true
        )
        return [baseline] + list.sorted { $0.createdAt > $1.createdAt }
    }

    func directory(for snapshotID: String?) -> URL? {
        guard let id = snapshotID, !id.isEmpty, id != Self.baselineID else { return nil }
        let dir = rootDir.appendingPathComponent(id, isDirectory: true)
        return fm.fileExists(atPath: dir.path) ? dir : nil
    }

    func createSnapshot(from sourceCacheDir: URL, label: String, currentCustom: [WebSnapshot]) -> WebSnapshot? {
        let id = "snap_\(Int(Date().timeIntervalSince1970 * 1000))"
        let dest = rootDir.appendingPathComponent(id, isDirectory: true)
        do {
            try fm.copyItem(at: sourceCacheDir, to: dest)
            let stats = LedgerCacheService.directoryStats(at: dest)
            let snap = WebSnapshot(
                id: id,
                label: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Snapshot" : label.trimmingCharacters(in: .whitespacesAndNewlines),
                createdAt: Date().timeIntervalSince1970,
                fileCount: stats.count,
                sizeBytes: stats.bytes,
                isBaseline: false
            )
            let updated = ([snap] + currentCustom).filter { !$0.isBaseline }
            saveMetadata(updated)
            return snap
        } catch {
            try? fm.removeItem(at: dest)
            return nil
        }
    }

    func deleteSnapshot(id: String, currentCustom: [WebSnapshot]) {
        guard id != Self.baselineID else { return }
        let dest = rootDir.appendingPathComponent(id, isDirectory: true)
        try? fm.removeItem(at: dest)
        let updated = currentCustom.filter { !$0.isBaseline && $0.id != id }
        saveMetadata(updated)
    }

    private func saveMetadata(_ customSnapshots: [WebSnapshot]) {
        if let data = try? JSONEncoder().encode(customSnapshots) {
            try? data.write(to: metadataURL, options: .atomic)
        }
    }
}
