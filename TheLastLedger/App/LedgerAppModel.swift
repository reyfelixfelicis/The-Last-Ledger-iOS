import Observation
import SwiftUI
import UIKit
import WebKit

@MainActor
@Observable
final class LedgerAppModel {
    let prefs = LedgerPreferences()
    let cacheService = LedgerCacheService()
    let translator = TranslatorService()
    let snapshotStore = SnapshotStore()
    private let networkMonitor = NetworkMonitor()

    // Persisted Preferences (mirrored for reactive SwiftUI updates)
    var language: AppLanguage
    var isTranslationEnabled: Bool
    var translationEngine: TranslationEngine
    var customDeepLxUrl: String
    var bilingualMode: BilingualMode
    var webLoadMode: WebLoadMode
    var autoSyncOnLaunch: Bool
    var webSourceMode: WebSourceMode
    var appearance: AppAppearance
    var accentPreset: AccentPreset
    var navPlacement: NavPlacement
    var isNavFloating: Bool
    var autoplayAudio: Bool
    var activeSnapshotId: String?
    var selectedIcon: LedgerAppIcon

    // Runtime UI State
    var isOnline = true
    var isPageLoading = false
    var isFullscreen = false
    var activeBaseURL: String = LedgerCacheService.primaryURL
    var syncPhase: SyncPhase = .idle
    var translationStatus: String?
    var toastMessage: String?
    var hapticTrigger = 0

    var cacheSizeFormatted = "0 KB"
    var translationCacheCount = 0
    var translationCacheSizeFormatted = "0 KB"
    var customGlossary: [String: String] = [:]
    var snapshots: [WebSnapshot] = []

    var engineProbes: [TranslationEngine: EngineProbeResult] = [:]
    var isProbingEngines = false
    var originProbes: [OriginProbeResult] = []
    var isProbingOrigins = false
    var updateCheckState: WebUpdateCheckState = .idle

    var pendingImportBackup: LedgerBackupPayload?
    var exportDocument: LedgerBackupDocument?
    var exportShareURL: URL?
    var isPresentingExporter = false

    // View Tokens
    var reloadToken = 0
    var hookToken = 0
    var showSettings = false
    var showSnapshots = false

    private weak var webView: WKWebView?
    private var syncTask: Task<Void, Never>?

    init() {
        self.language = prefs.language
        self.isTranslationEnabled = prefs.isTranslationEnabled
        self.translationEngine = prefs.translationEngine
        self.customDeepLxUrl = prefs.customDeepLxUrl
        self.bilingualMode = prefs.bilingualMode
        self.webLoadMode = prefs.webLoadMode
        self.autoSyncOnLaunch = prefs.autoSyncOnLaunch
        self.webSourceMode = prefs.webSourceMode
        self.appearance = prefs.appearance
        self.accentPreset = prefs.accentPreset
        self.navPlacement = prefs.navPlacement
        self.isNavFloating = prefs.isNavFloating
        self.autoplayAudio = prefs.autoplayAudio
        self.activeSnapshotId = prefs.activeSnapshotId
        self.selectedIcon = prefs.selectedIcon

        cacheService.activeSnapshotDir = snapshotStore.directory(for: activeSnapshotId)
        refreshStats()
        refreshGlossary()
        refreshSnapshots()

        networkMonitor.onChange = { [weak self] online in
            self?.isOnline = online
        }

        Task {
            activeBaseURL = await cacheService.resolveActiveBaseURL(mode: webSourceMode)
            if isOnline && activeSnapshotId == nil && autoSyncOnLaunch {
                syncNow()
            }
        }
    }

    func attachWebView(_ webView: WKWebView) {
        self.webView = webView
    }

    func evaluateJS(_ js: String) {
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }

    func t(_ key: String, _ args: CVarArg...) -> String {
        let base = L10n.string(key, language)
        guard !args.isEmpty else { return base }
        return String(format: base, arguments: args)
    }

    func triggerHaptic() {
        hapticTrigger += 1
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Preferences Actions

    func setLanguage(_ next: AppLanguage) {
        language = next
        prefs.language = next
        refreshSnapshots()
        reloadToken += 1
        triggerHaptic()
    }

    func setTranslationEnabled(_ enabled: Bool) {
        isTranslationEnabled = enabled
        prefs.isTranslationEnabled = enabled
        if !enabled { translationStatus = nil }
        reloadToken += 1
        triggerHaptic()
    }

    func setTranslationEngine(_ engine: TranslationEngine) {
        translationEngine = engine
        prefs.translationEngine = engine
        if engine == .off { translationStatus = nil }
        reloadToken += 1
        triggerHaptic()
    }

    func saveDeepLxUrl(_ url: String) {
        customDeepLxUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        prefs.customDeepLxUrl = customDeepLxUrl
        showToast(t("msg_deeplx_saved"))
        triggerHaptic()
    }

    func setBilingualMode(_ mode: BilingualMode) {
        bilingualMode = mode
        prefs.bilingualMode = mode
        reloadToken += 1
        triggerHaptic()
    }

    func setWebLoadMode(_ mode: WebLoadMode) {
        webLoadMode = mode
        prefs.webLoadMode = mode
        reloadToken += 1
        triggerHaptic()
    }

    func setAutoSyncOnLaunch(_ enabled: Bool) {
        autoSyncOnLaunch = enabled
        prefs.autoSyncOnLaunch = enabled
        if !enabled { cancelSync() }
        triggerHaptic()
    }

    func setWebSourceMode(_ mode: WebSourceMode) {
        webSourceMode = mode
        prefs.webSourceMode = mode
        updateCheckState = .idle
        Task {
            activeBaseURL = await cacheService.resolveActiveBaseURL(mode: mode)
            reloadToken += 1
        }
        triggerHaptic()
    }

    func setAppearance(_ next: AppAppearance) {
        appearance = next
        prefs.appearance = next
        triggerHaptic()
    }

    func setAccentPreset(_ preset: AccentPreset) {
        accentPreset = preset
        prefs.accentPreset = preset
        triggerHaptic()
    }

    func setNavPlacement(_ placement: NavPlacement) {
        navPlacement = placement
        prefs.navPlacement = placement
        triggerHaptic()
    }

    func setNavFloating(_ floating: Bool) {
        isNavFloating = floating
        prefs.isNavFloating = floating
        triggerHaptic()
    }

    func setAutoplayAudio(_ autoplay: Bool) {
        autoplayAudio = autoplay
        prefs.autoplayAudio = autoplay
        triggerHaptic()
    }

    func setAppIcon(_ icon: LedgerAppIcon) {
        guard UIApplication.shared.supportsAlternateIcons else {
            selectedIcon = icon
            prefs.selectedIcon = icon
            return
        }
        UIApplication.shared.setAlternateIconName(icon.alternateIconName) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if error == nil {
                    self.selectedIcon = icon
                    self.prefs.selectedIcon = icon
                    self.triggerHaptic()
                    self.showToast(self.t("msg_icon_updated"))
                } else {
                    self.showToast(self.t("msg_icon_failed"))
                }
            }
        }
    }

    // MARK: - Sync & Update Check

    func syncNow() {
        guard isOnline else {
            showToast(t("msg_offline"))
            return
        }
        syncTask?.cancel()
        syncPhase = .syncing(step: t("status_connecting"), progress: 0.05)
        syncTask = Task {
            do {
                let count = try await cacheService.syncLatest(mode: webSourceMode) { progress, detail in
                    Task { @MainActor in
                        self.syncPhase = .syncing(step: detail, progress: progress)
                    }
                }
                syncPhase = .success(filesUpdated: count)
                updateCheckState = .idle
                refreshStats()
                reloadToken += 1
                triggerHaptic()
                showToast(t("msg_sync_done"))
                try? await Task.sleep(for: .seconds(1.2))
                if case .success = syncPhase { syncPhase = .idle }
            } catch is CancellationError {
                syncPhase = .idle
            } catch {
                syncPhase = .error(error.localizedDescription)
                showToast(t("msg_sync_failed"))
                try? await Task.sleep(for: .seconds(2.0))
                if case .error = syncPhase { syncPhase = .idle }
            }
        }
    }

    func cancelSync() {
        syncTask?.cancel()
        syncTask = nil
        syncPhase = .idle
        triggerHaptic()
    }

    func probeEngines() {
        guard !isProbingEngines else { return }
        guard isOnline else { showToast(t("msg_offline")); return }
        isProbingEngines = true
        Task {
            engineProbes = await translator.probeEngines(targetLanguage: language, deepLxUrl: customDeepLxUrl)
            isProbingEngines = false
            triggerHaptic()
        }
    }

    func probeOrigins() {
        guard !isProbingOrigins else { return }
        guard isOnline else { showToast(t("msg_offline")); return }
        isProbingOrigins = true
        Task {
            originProbes = await cacheService.probeOrigins()
            isProbingOrigins = false
            triggerHaptic()
        }
    }

    func checkForUpdate() {
        if case .checking = updateCheckState { return }
        guard isOnline else { showToast(t("msg_offline")); return }
        updateCheckState = .checking
        Task {
            updateCheckState = await cacheService.checkForUpdate(mode: webSourceMode)
            triggerHaptic()
        }
    }

    // MARK: - Glossary & Snapshots

    func refreshGlossary() {
        customGlossary = translator.glossarySnapshot()
    }

    func saveGlossaryEntry(source: String, target: String) {
        translator.saveGlossaryEntry(source: source, target: target)
        refreshGlossary()
        hookToken += 1
        triggerHaptic()
        showToast(t("msg_glossary_saved"))
    }

    func deleteGlossaryEntry(source: String) {
        translator.deleteGlossaryEntry(source: source)
        refreshGlossary()
        hookToken += 1
        triggerHaptic()
    }

    func refreshSnapshots() {
        let stats = LedgerCacheService.directoryStats(at: cacheService.cacheDir)
        snapshots = snapshotStore.loadSnapshots(language: language, baselineBytes: stats.bytes, baselineCount: stats.count)
    }

    func createSnapshot(label: String) {
        if snapshotStore.createSnapshot(from: cacheService.cacheDir, label: label, currentCustom: snapshots) != nil {
            refreshSnapshots()
            refreshStats()
            triggerHaptic()
            showToast(t("msg_snapshot_saved"))
        }
    }

    func activateSnapshot(_ id: String) {
        let targetID = (id == SnapshotStore.baselineID) ? nil : id
        activeSnapshotId = targetID
        prefs.activeSnapshotId = targetID
        cacheService.activeSnapshotDir = snapshotStore.directory(for: targetID)
        refreshStats()
        reloadToken += 1
        triggerHaptic()
    }

    func deleteSnapshot(_ id: String) {
        if activeSnapshotId == id { activateSnapshot(SnapshotStore.baselineID) }
        snapshotStore.deleteSnapshot(id: id, currentCustom: snapshots)
        refreshSnapshots()
        refreshStats()
        triggerHaptic()
    }

    // MARK: - Cache & Cross-Platform Backup

    func refreshStats() {
        let web = cacheService.cacheStats()
        cacheSizeFormatted = LedgerCacheService.formatBytes(web.bytes)
        let trans = translator.cacheStats()
        translationCacheCount = trans.count
        translationCacheSizeFormatted = LedgerCacheService.formatBytes(trans.bytes)
    }

    func clearWebCache() {
        activateSnapshot(SnapshotStore.baselineID)
        cacheService.clearCache()
        translator.clearCache()
        refreshStats()
        reloadToken += 1
        triggerHaptic()
        showToast(t("msg_cache_cleared"))
    }

    func clearTranslationCache() {
        translator.clearCache()
        refreshStats()
        reloadToken += 1
        triggerHaptic()
        showToast(t("msg_trans_cleared"))
    }

    func prepareBackupExport(openFilePicker: Bool) {
        let readJS = "(function(){try{var o={};for(var i=0;i<localStorage.length;i++){var k=localStorage.key(i);if(k!==null)o[k]=localStorage.getItem(k)||'';}return JSON.stringify(o);}catch(e){return '{}';}})();"
        guard let webView else {
            finishBackupBuild(storage: [:], openFilePicker: openFilePicker)
            return
        }
        webView.evaluateJavaScript(readJS) { [weak self] raw, _ in
            Task { @MainActor in
                var storage: [String: String] = [:]
                if let str = raw as? String,
                   let data = str.data(using: .utf8),
                   let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                    storage = parsed
                }
                self?.finishBackupBuild(storage: storage, openFilePicker: openFilePicker)
            }
        }
    }

    private func finishBackupBuild(storage: [String: String], openFilePicker: Bool) {
        let payload = LedgerBackupPayload(localStorage: storage, customGlossary: translator.glossarySnapshot())
        guard let data = try? JSONEncoder().encode(payload) else {
            showToast(t("msg_backup_failed"))
            return
        }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(LedgerBackupPayload.suggestedFileName())
        try? data.write(to: tempURL, options: .atomic)
        exportShareURL = tempURL
        if openFilePicker {
            exportDocument = LedgerBackupDocument(data: data)
            isPresentingExporter = true
        }
    }

    func handleImportURL(_ url: URL) {
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(LedgerBackupPayload.self, from: data) else {
            showToast(t("msg_backup_invalid"))
            return
        }
        pendingImportBackup = payload
    }

    func confirmImportBackup() {
        guard let payload = pendingImportBackup else { return }
        pendingImportBackup = nil
        translator.replaceGlossary(with: payload.customGlossary)
        refreshGlossary()
        if let data = try? JSONSerialization.data(withJSONObject: payload.localStorage),
           let json = String(data: data, encoding: .utf8) {
            let js = "(function(){try{var d=\(json);localStorage.clear();Object.keys(d).forEach(function(k){localStorage.setItem(k,String(d[k]));});return true;}catch(e){return false;}})();"
            webView?.evaluateJavaScript(js) { [weak self] _, _ in
                Task { @MainActor in
                    self?.reloadToken += 1
                    self?.hookToken += 1
                }
            }
        }
        triggerHaptic()
        showToast(t("msg_backup_restored"))
    }
}
