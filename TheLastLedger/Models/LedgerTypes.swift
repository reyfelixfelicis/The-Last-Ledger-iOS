import SwiftUI
import UniformTypeIdentifiers

enum AppLanguage: String, CaseIterable, Identifiable {
    case zhCN = "zh-CN"
    case zhTW = "zh-TW"
    case en = "en"

    var id: String { rawValue }

    var lprojName: String {
        switch self {
        case .zhCN: return "zh-Hans"
        case .zhTW: return "zh-Hant"
        case .en: return "en"
        }
    }

    var nativeLabel: String {
        switch self {
        case .zhCN: return "简体中文"
        case .zhTW: return "繁體中文"
        case .en: return "English"
        }
    }

    var isTraditional: Bool { self == .zhTW }
}

enum TranslationEngine: String, CaseIterable, Identifiable {
    case auto = "AUTO"
    case builtin = "BUILTIN_HOOK"
    case google = "GOOGLE"
    case youdao = "YOUDAO"
    case myMemory = "MYMEMORY"
    case deepLX = "DEEPLX"
    case off = "OFF"

    var id: String { rawValue }
}

enum BilingualMode: String, CaseIterable, Identifiable {
    case direct = "DIRECT_TRANSLATION"
    case dual = "BILINGUAL_DUAL"

    var id: String { rawValue }
}

enum WebLoadMode: String, CaseIterable, Identifiable {
    case localSnapshot = "LOCAL_SNAPSHOT"
    case liveOnline = "LIVE_ONLINE"

    var id: String { rawValue }
}

enum WebSourceMode: String, CaseIterable, Identifiable {
    case auto = "AUTO"
    case primaryVercel = "PRIMARY_VERCEL"
    case chinaMirror = "CHINA_MIRROR"

    var id: String { rawValue }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentPreset: String, CaseIterable, Identifiable {
    case antiqueGold = "gold"
    case bronzeLeather = "leather"
    case harborEmerald = "emerald"
    case royalIndigo = "indigo"
    case merchantCrimson = "crimson"
    case portSlate = "slate"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .antiqueGold: return Color(red: 0.831, green: 0.686, blue: 0.216)
        case .bronzeLeather: return Color(red: 0.431, green: 0.294, blue: 0.118)
        case .harborEmerald: return Color(red: 0.180, green: 0.490, blue: 0.322)
        case .royalIndigo: return Color(red: 0.247, green: 0.318, blue: 0.710)
        case .merchantCrimson: return Color(red: 0.663, green: 0.196, blue: 0.149)
        case .portSlate: return Color(red: 0.271, green: 0.353, blue: 0.392)
        }
    }

    func title(for lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.antiqueGold, .en): return "Ledger Gold"
        case (.antiqueGold, _): return "古籍金"
        case (.bronzeLeather, .en): return "Bronze"
        case (.bronzeLeather, .zhCN): return "青铜棕"
        case (.bronzeLeather, .zhTW): return "青銅棕"
        case (.harborEmerald, .en): return "Emerald"
        case (.harborEmerald, .zhCN): return "翡翠绿"
        case (.harborEmerald, .zhTW): return "翡翠綠"
        case (.royalIndigo, .en): return "Indigo"
        case (.royalIndigo, .zhCN): return "皇家靛"
        case (.royalIndigo, .zhTW): return "皇家靛"
        case (.merchantCrimson, .en): return "Crimson"
        case (.merchantCrimson, .zhCN): return "绛红"
        case (.merchantCrimson, .zhTW): return "絳紅"
        case (.portSlate, .en): return "Slate"
        case (.portSlate, _): return "岩灰"
        }
    }
}

enum NavPlacement: String, CaseIterable, Identifiable {
    case bottom = "BOTTOM"
    case top = "TOP"

    var id: String { rawValue }
}

enum LedgerAppIcon: String, CaseIterable, Identifiable {
    case primary = "AppIcon"
    case slate = "CompassSlate"
    case ivory = "CompassIvory"
    case indigo = "CompassIndigo"

    var id: String { rawValue }

    var alternateIconName: String? {
        self == .primary ? nil : rawValue
    }

    var previewGradient: [Color] {
        switch self {
        case .primary: return [Color(red: 0.35, green: 0.24, blue: 0.15), Color(red: 0.16, green: 0.11, blue: 0.08)]
        case .slate: return [Color(red: 0.20, green: 0.26, blue: 0.33), Color(red: 0.09, green: 0.12, blue: 0.16)]
        case .ivory: return [Color(red: 0.96, green: 0.93, blue: 0.88), Color(red: 0.82, green: 0.77, blue: 0.68)]
        case .indigo: return [Color(red: 0.23, green: 0.28, blue: 0.54), Color(red: 0.10, green: 0.12, blue: 0.28)]
        }
    }

    var previewSymbolColor: Color {
        switch self {
        case .primary: return Color(red: 0.95, green: 0.82, blue: 0.45)
        case .slate: return Color(red: 0.86, green: 0.91, blue: 0.96)
        case .ivory: return Color(red: 0.43, green: 0.29, blue: 0.12)
        case .indigo: return Color(red: 0.93, green: 0.86, blue: 0.61)
        }
    }

    func displayName(for lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.primary, .en): return "Antique Leather Gold"
        case (.primary, .zhCN): return "古籍皮金"
        case (.primary, .zhTW): return "古籍皮金"
        case (.slate, .en): return "Midnight Slate"
        case (.slate, _): return "午夜岩蓝"
        case (.ivory, .en): return "Parchment Ivory"
        case (.ivory, .zhCN): return "羊皮象牙"
        case (.ivory, .zhTW): return "羊皮象牙"
        case (.indigo, .en): return "Royal Indigo"
        case (.indigo, .zhCN): return "皇家靛青"
        case (.indigo, .zhTW): return "皇家靛青"
        }
    }
}

struct EngineProbeResult: Equatable, Identifiable {
    let engine: TranslationEngine
    let reachable: Bool
    let latencyMs: Int
    var id: String { engine.rawValue }
}

struct OriginProbeResult: Equatable, Identifiable {
    let host: String
    let url: String
    let reachable: Bool
    let latencyMs: Int
    let httpCode: Int
    var id: String { host }
}

enum WebUpdateCheckState: Equatable {
    case idle
    case checking
    case upToDate(originUrl: String, buildId: String)
    case updateAvailable(originUrl: String, remoteBuildId: String)
    case error(String)
}

enum SyncPhase: Equatable {
    case idle
    case syncing(step: String, progress: Double)
    case success(filesUpdated: Int)
    case error(String)
}

struct WebSnapshot: Codable, Identifiable, Equatable {
    let id: String
    let label: String
    let createdAt: TimeInterval
    let fileCount: Int
    let sizeBytes: Int64
    let isBaseline: Bool

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return isBaseline ? "1598-11-01" : formatter.string(from: Date(timeIntervalSince1970: createdAt))
    }
}

/// Cross-platform JSON backup schema matching the Android v1.2 edition exactly.
struct LedgerBackupPayload: Codable, Equatable {
    let version: Int
    let exportedAt: Int64
    let localStorage: [String: String]
    let customGlossary: [String: String]

    init(
        version: Int = 1,
        exportedAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        localStorage: [String: String],
        customGlossary: [String: String]
    ) {
        self.version = version
        self.exportedAt = exportedAt
        self.localStorage = localStorage
        self.customGlossary = customGlossary
    }

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(exportedAt) / 1000.0))
    }

    static func suggestedFileName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return "last_ledger_backup_\(formatter.string(from: Date())).json"
    }
}

struct LedgerBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data = Data("{}".utf8)) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
