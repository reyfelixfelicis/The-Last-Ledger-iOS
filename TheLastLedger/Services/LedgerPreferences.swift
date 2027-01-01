import Foundation

final class LedgerPreferences {
    private let defaults = UserDefaults.standard

    private enum Key {
        static let language = "ledger_language_code"
        static let translationEnabled = "ledger_translation_enabled"
        static let translationEngine = "ledger_translation_engine"
        static let customDeepLxUrl = "ledger_custom_deeplx_url"
        static let bilingualMode = "ledger_bilingual_mode"
        static let webLoadMode = "ledger_web_load_mode"
        static let autoSyncOnLaunch = "ledger_auto_sync_launch"
        static let webSourceMode = "ledger_web_source_mode"
        static let appearance = "ledger_appearance"
        static let accentPreset = "ledger_accent_preset"
        static let navPlacement = "ledger_nav_placement"
        static let isNavFloating = "ledger_nav_floating"
        static let autoplayAudio = "ledger_autoplay_audio"
        static let activeSnapshotId = "ledger_active_snapshot_id"
        static let selectedIcon = "ledger_selected_icon"
    }

    var language: AppLanguage {
        get { AppLanguage(rawValue: defaults.string(forKey: Key.language) ?? "") ?? .zhCN }
        set { defaults.set(newValue.rawValue, forKey: Key.language) }
    }

    var isTranslationEnabled: Bool {
        get { defaults.object(forKey: Key.translationEnabled) == nil ? true : defaults.bool(forKey: Key.translationEnabled) }
        set { defaults.set(newValue, forKey: Key.translationEnabled) }
    }

    var translationEngine: TranslationEngine {
        get { TranslationEngine(rawValue: defaults.string(forKey: Key.translationEngine) ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: Key.translationEngine) }
    }

    var customDeepLxUrl: String {
        get { defaults.string(forKey: Key.customDeepLxUrl) ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Key.customDeepLxUrl) }
    }

    var bilingualMode: BilingualMode {
        get { BilingualMode(rawValue: defaults.string(forKey: Key.bilingualMode) ?? "") ?? .direct }
        set { defaults.set(newValue.rawValue, forKey: Key.bilingualMode) }
    }

    var webLoadMode: WebLoadMode {
        get { WebLoadMode(rawValue: defaults.string(forKey: Key.webLoadMode) ?? "") ?? .localSnapshot }
        set { defaults.set(newValue.rawValue, forKey: Key.webLoadMode) }
    }

    var autoSyncOnLaunch: Bool {
        get { defaults.object(forKey: Key.autoSyncOnLaunch) == nil ? true : defaults.bool(forKey: Key.autoSyncOnLaunch) }
        set { defaults.set(newValue, forKey: Key.autoSyncOnLaunch) }
    }

    var webSourceMode: WebSourceMode {
        get { WebSourceMode(rawValue: defaults.string(forKey: Key.webSourceMode) ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: Key.webSourceMode) }
    }

    var appearance: AppAppearance {
        get { AppAppearance(rawValue: defaults.string(forKey: Key.appearance) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Key.appearance) }
    }

    var accentPreset: AccentPreset {
        get { AccentPreset(rawValue: defaults.string(forKey: Key.accentPreset) ?? "") ?? .antiqueGold }
        set { defaults.set(newValue.rawValue, forKey: Key.accentPreset) }
    }

    var navPlacement: NavPlacement {
        get { NavPlacement(rawValue: defaults.string(forKey: Key.navPlacement) ?? "") ?? .bottom }
        set { defaults.set(newValue.rawValue, forKey: Key.navPlacement) }
    }

    var isNavFloating: Bool {
        get { defaults.object(forKey: Key.isNavFloating) == nil ? true : defaults.bool(forKey: Key.isNavFloating) }
        set { defaults.set(newValue, forKey: Key.isNavFloating) }
    }

    var autoplayAudio: Bool {
        get { defaults.bool(forKey: Key.autoplayAudio) }
        set { defaults.set(newValue, forKey: Key.autoplayAudio) }
    }

    var activeSnapshotId: String? {
        get { defaults.string(forKey: Key.activeSnapshotId) }
        set { defaults.set(newValue, forKey: Key.activeSnapshotId) }
    }

    var selectedIcon: LedgerAppIcon {
        get { LedgerAppIcon(rawValue: defaults.string(forKey: Key.selectedIcon) ?? "") ?? .primary }
        set { defaults.set(newValue.rawValue, forKey: Key.selectedIcon) }
    }
}

/// Instant runtime localization resolver matching the selected in-app language.
enum L10n {
    static func string(_ key: String, _ language: AppLanguage, _ args: CVarArg...) -> String {
        let bundle: Bundle
        if let path = Bundle.main.path(forResource: language.lprojName, ofType: "lproj"),
           let localizedBundle = Bundle(path: path) {
            bundle = localizedBundle
        } else {
            bundle = .main
        }
        let template = bundle.localizedString(forKey: key, value: key, table: nil)
        guard !args.isEmpty else { return template }
        return String(format: template, arguments: args)
    }
}
