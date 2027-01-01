import Foundation

final class TranslatorService {
    private static let batchDelimiter = "\n@@@SEP@@@\n"
    private static let userAgent = LedgerCacheService.userAgent
    private static let maxCacheEntries = 4000

    private let fm = FileManager.default
    private let cacheURL: URL
    private let glossaryURL: URL
    private let session: URLSession
    private let probeSession: URLSession

    private let lock = NSLock()
    private var memoryCache: [String: String] = [:]
    private var builtinDictCache: [String: String] = [:]
    private var customGlossary: [String: String] = [:]
    private var lastPersist: Date = .distantPast

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Translator", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheURL = dir.appendingPathComponent("translation_cache.json")
        self.glossaryURL = dir.appendingPathComponent("custom_glossary.json")

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        self.session = URLSession(configuration: cfg)

        let pCfg = URLSessionConfiguration.ephemeral
        pCfg.timeoutIntervalForRequest = 4.5
        pCfg.timeoutIntervalForResource = 6
        self.probeSession = URLSession(configuration: pCfg)

        loadDiskCache()
        loadGlossary()
    }

    func builtinDictionaryJSON(for language: AppLanguage) -> String {
        let file = language.isTraditional ? "zh_tw.json" : "zh_cn.json"
        lock.lock()
        if let hit = builtinDictCache[file] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        var loaded = "{}"
        if let res = Bundle.main.resourceURL {
            for candidate in [
                res.appendingPathComponent("Resources/translations/\(file)"),
                res.appendingPathComponent("translations/\(file)")
            ] {
                if let text = try? String(contentsOf: candidate, encoding: .utf8), !text.isEmpty {
                    loaded = text
                    break
                }
            }
        }
        lock.lock()
        builtinDictCache[file] = loaded
        lock.unlock()
        return loaded
    }

    func mergedDictionaryJSON(for language: AppLanguage) -> String {
        let base = builtinDictionaryJSON(for: language)
        let glossary = glossarySnapshot()
        guard !glossary.isEmpty,
              let baseData = base.data(using: .utf8),
              var dict = (try? JSONSerialization.jsonObject(with: baseData)) as? [String: String] else {
            return base
        }
        for (src, dst) in glossary {
            dict[src] = dst
        }
        guard let mergedData = try? JSONSerialization.data(withJSONObject: dict) else {
            return base
        }
        return String(decoding: mergedData, as: UTF8.self)
    }

    func glossarySnapshot() -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        return customGlossary
    }

    func saveGlossaryEntry(source: String, target: String) {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !t.isEmpty else { return }
        lock.lock()
        customGlossary[s] = t
        let snapshot = customGlossary
        lock.unlock()
        persistGlossary(snapshot)
    }

    func deleteGlossaryEntry(source: String) {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        customGlossary.removeValue(forKey: s)
        let snapshot = customGlossary
        lock.unlock()
        persistGlossary(snapshot)
    }

    func replaceGlossary(with entries: [String: String]) {
        var cleaned: [String: String] = [:]
        for (k, v) in entries {
            let kt = k.trimmingCharacters(in: .whitespacesAndNewlines)
            let vt = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if !kt.isEmpty && !vt.isEmpty { cleaned[kt] = vt }
        }
        lock.lock()
        customGlossary = cleaned
        lock.unlock()
        persistGlossary(cleaned)
    }

    func cacheStats() -> (count: Int, bytes: Int64) {
        lock.lock()
        let count = memoryCache.count
        lock.unlock()
        let attrs = try? fm.attributesOfItem(atPath: cacheURL.path)
        let bytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        return (count, bytes)
    }

    func clearCache() {
        lock.lock()
        memoryCache.removeAll()
        lastPersist = .distantPast
        lock.unlock()
        try? fm.removeItem(at: cacheURL)
    }

    func probeEngines(targetLanguage: AppLanguage, deepLxUrl: String) async -> [TranslationEngine: EngineProbeResult] {
        let tl = targetLanguage.isTraditional ? "zh-TW" : "zh-CN"
        var candidates: [TranslationEngine] = [.google, .youdao, .myMemory]
        let cleanDeepLx = deepLxUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanDeepLx.hasPrefix("http://") || cleanDeepLx.hasPrefix("https://") {
            candidates.append(.deepLX)
        }
        return await withTaskGroup(of: EngineProbeResult.self) { group in
            for eng in candidates {
                group.addTask {
                    let start = Date()
                    let sample = ["Ledger"]
                    let res: [String: String]?
                    switch eng {
                    case .google:
                        res = try? await self.googleBatch(sample, targetLang: tl, clientTag: "gtx", using: self.probeSession)
                    case .youdao:
                        res = try? await self.youdaoBatch(sample, targetLang: tl, using: self.probeSession)
                    case .myMemory:
                        res = try? await self.myMemoryBatch(sample, targetLang: tl, using: self.probeSession)
                    case .deepLX:
                        res = try? await self.deepLxBatch(sample, targetLang: tl, endpoint: cleanDeepLx, using: self.probeSession)
                    default:
                        res = nil
                    }
                    let ms = Int(Date().timeIntervalSince(start) * 1000)
                    let ok = !(res?.isEmpty ?? true)
                    return EngineProbeResult(engine: eng, reachable: ok, latencyMs: ok ? ms : -1)
                }
            }
            var map: [TranslationEngine: EngineProbeResult] = [:]
            for await r in group { map[r.engine] = r }
            return map
        }
    }

    func translateBatch(
        texts: [String],
        targetLanguage: AppLanguage,
        engine: TranslationEngine,
        deepLxUrl: String
    ) async -> (translations: [String: String], activeEngine: String) {
        if texts.isEmpty || targetLanguage == .en || engine == .off {
            return ([:], "OFF")
        }
        if engine == .builtin {
            return ([:], "BUILTIN")
        }

        let tl = targetLanguage.isTraditional ? "zh-TW" : "zh-CN"
        var resolved: [String: String] = [:]
        var uncached: [String] = []
        var seen = Set<String>()

        lock.lock()
        for raw in texts {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.count >= 2, !seen.contains(t) else { continue }
            seen.insert(t)
            if let override = customGlossary[t] {
                resolved[t] = override
                continue
            }
            let key = "\(engine.rawValue)|\(tl)|\(t)"
            let autoKey = "AUTO|\(tl)|\(t)"
            if let cached = memoryCache[key] ?? (engine == .auto ? memoryCache[autoKey] : nil) {
                resolved[t] = cached
            } else {
                uncached.append(t)
            }
        }
        lock.unlock()

        if uncached.isEmpty {
            return (resolved, engine.rawValue)
        }

        let chain = providerChain(for: engine, deepLxUrl: deepLxUrl, targetLang: tl)
        var used = "BUILTIN"

        for provider in chain {
            let batch: [String: String]?
            do {
                switch provider {
                case "GOOGLE_GTX":
                    batch = try await googleBatch(uncached, targetLang: tl, clientTag: "gtx", using: session)
                case "GOOGLE_AT":
                    batch = try await googleBatch(uncached, targetLang: tl, clientTag: "at", using: session)
                case "GOOGLE_TW_OB":
                    batch = try await googleBatch(uncached, targetLang: tl, clientTag: "tw-ob", using: session)
                case "YOUDAO":
                    batch = try await youdaoBatch(uncached, targetLang: tl, using: session)
                case "MYMEMORY":
                    batch = try await myMemoryBatch(uncached, targetLang: tl, using: session)
                case "DEEPLX":
                    batch = try await deepLxBatch(uncached, targetLang: tl, endpoint: deepLxUrl, using: session)
                default:
                    batch = nil
                }
            } catch {
                batch = nil
            }

            if let batch, !batch.isEmpty {
                used = provider.hasPrefix("GOOGLE") ? "GOOGLE" : provider
                var changed = false
                lock.lock()
                for (src, dst) in batch where !dst.isEmpty && dst != src {
                    resolved[src] = dst
                    let k1 = "\(engine.rawValue)|\(tl)|\(src)"
                    let k2 = "\(used)|\(tl)|\(src)"
                    if memoryCache[k1] != dst { memoryCache[k1] = dst; changed = true }
                    if memoryCache[k2] != dst { memoryCache[k2] = dst; changed = true }
                }
                lock.unlock()
                if changed { persistCacheIfDue() }
                break
            }
        }
        return (resolved, used)
    }

    private func providerChain(for engine: TranslationEngine, deepLxUrl: String, targetLang: String) -> [String] {
        let hasDeepLx = deepLxUrl.hasPrefix("http://") || deepLxUrl.hasPrefix("https://")
        switch engine {
        case .auto:
            var list: [String] = []
            if hasDeepLx { list.append("DEEPLX") }
            list.append(contentsOf: ["GOOGLE_GTX", "GOOGLE_AT"])
            if targetLang == "zh-CN" { list.append("YOUDAO") }
            list.append("MYMEMORY")
            if targetLang == "zh-TW" { list.append("YOUDAO") }
            return list
        case .google:
            return ["GOOGLE_GTX", "GOOGLE_AT", "GOOGLE_TW_OB", "MYMEMORY"]
        case .youdao:
            return ["YOUDAO", "GOOGLE_GTX", "MYMEMORY"]
        case .myMemory:
            return ["MYMEMORY", "GOOGLE_GTX"]
        case .deepLX:
            return hasDeepLx ? ["DEEPLX", "GOOGLE_GTX", "MYMEMORY"] : ["GOOGLE_GTX", "MYMEMORY"]
        case .builtin, .off:
            return []
        }
    }

    private func googleBatch(_ texts: [String], targetLang: String, clientTag: String, using http: URLSession) async throws -> [String: String]? {
        guard let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=\(clientTag)&sl=en&tl=\(targetLang)&dt=t") else {
            return nil
        }
        let joined = texts.joined(separator: Self.batchDelimiter)
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "q", value: joined)]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        req.httpBody = components.percentEncodedQuery?.data(using: .utf8)

        let (data, resp) = try await http.data(for: req)
        guard let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else {
            return nil
        }
        let full = segments.compactMap { ($0 as? [Any])?.first as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = full.components(separatedBy: "@@@SEP@@@").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if parts.count == texts.count {
            var out: [String: String] = [:]
            for i in texts.indices { out[texts[i]] = parts[i] }
            return out
        }
        if texts.count <= 5 {
            var out: [String: String] = [:]
            for t in texts {
                if let single = try? await googleSingle(t, sourceLang: "en", targetLang: targetLang, clientTag: clientTag, using: http) {
                    out[t] = single
                }
            }
            return out.isEmpty ? nil : out
        }
        return nil
    }

    private func googleSingle(_ text: String, sourceLang: String, targetLang: String, clientTag: String, using http: URLSession) async throws -> String? {
        guard var comps = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else { return nil }
        comps.queryItems = [
            URLQueryItem(name: "client", value: clientTag),
            URLQueryItem(name: "sl", value: sourceLang),
            URLQueryItem(name: "tl", value: targetLang),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]
        guard let url = comps.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await http.data(for: req)
        guard let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else { return nil }
        let out = segments.compactMap { ($0 as? [Any])?.first as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? nil : out
    }

    private func youdaoBatch(_ texts: [String], targetLang: String, using http: URLSession) async throws -> [String: String]? {
        var out: [String: String] = [:]
        for t in texts {
            guard var comps = URLComponents(string: "https://dict.youdao.com/jsonapi_s") else { continue }
            comps.queryItems = [
                URLQueryItem(name: "doctype", value: "json"),
                URLQueryItem(name: "jsonversion", value: "4"),
                URLQueryItem(name: "q", value: t)
            ]
            guard let url = comps.url else { continue }
            var req = URLRequest(url: url)
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await http.data(for: req),
               let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let fanyi = json["fanyi"] as? [String: Any],
               let tran = (fanyi["tran"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !tran.isEmpty {
                if targetLang == "zh-TW" {
                    out[t] = (try? await googleSingle(tran, sourceLang: "zh-CN", targetLang: "zh-TW", clientTag: "gtx", using: http)) ?? tran
                } else {
                    out[t] = tran
                }
            }
        }
        return out.isEmpty ? nil : out
    }

    private func myMemoryBatch(_ texts: [String], targetLang: String, using http: URLSession) async throws -> [String: String]? {
        var out: [String: String] = [:]
        for t in texts.prefix(8) {
            guard var comps = URLComponents(string: "https://api.mymemory.translated.net/get") else { continue }
            comps.queryItems = [
                URLQueryItem(name: "q", value: t),
                URLQueryItem(name: "langpair", value: "en|\(targetLang)")
            ]
            guard let url = comps.url else { continue }
            var req = URLRequest(url: url)
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await http.data(for: req),
               let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (json["responseStatus"] as? Int) == 200,
               let rd = json["responseData"] as? [String: Any],
               let tran = (rd["translatedText"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !tran.isEmpty {
                out[t] = tran
            }
        }
        return out.isEmpty ? nil : out
    }

    private func deepLxBatch(_ texts: [String], targetLang: String, endpoint: String, using http: URLSession) async throws -> [String: String]? {
        let clean = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: clean), clean.hasPrefix("http://") || clean.hasPrefix("https://") else { return nil }
        let payload: [String: String] = [
            "text": texts.joined(separator: Self.batchDelimiter),
            "source_lang": "EN",
            "target_lang": targetLang == "zh-TW" ? "ZH-HANT" : "ZH"
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await http.data(for: req)
        guard let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let translated = (json["data"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !translated.isEmpty else { return nil }
        let parts = translated.components(separatedBy: "@@@SEP@@@").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == texts.count else { return nil }
        var out: [String: String] = [:]
        for i in texts.indices { out[texts[i]] = parts[i] }
        return out
    }

    private func loadDiskCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let decoded = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return }
        memoryCache = decoded
    }

    private func persistCacheIfDue() {
        lock.lock()
        guard Date().timeIntervalSince(lastPersist) >= 1.5 else {
            lock.unlock()
            return
        }
        lastPersist = Date()
        var snapshot = memoryCache
        if snapshot.count > Self.maxCacheEntries {
            snapshot = Dictionary(uniqueKeysWithValues: Array(snapshot.prefix(Self.maxCacheEntries)))
        }
        lock.unlock()
        if let data = try? JSONSerialization.data(withJSONObject: snapshot) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private func loadGlossary() {
        guard let data = try? Data(contentsOf: glossaryURL),
              let decoded = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return }
        customGlossary = decoded
    }

    private func persistGlossary(_ snapshot: [String: String]) {
        if let data = try? JSONSerialization.data(withJSONObject: snapshot, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: glossaryURL, options: .atomic)
        }
    }
}
