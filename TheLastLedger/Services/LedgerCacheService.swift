import CryptoKit
import Foundation

final class LedgerCacheService {
    static let primaryHost = "the-last-ledger.vercel.app"
    static let mirrorHost = "the-last-ledger.de5.net"
    static let primaryURL = "https://\(primaryHost)"
    static let mirrorURL = "https://\(mirrorHost)"
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    private let fm = FileManager.default
    let cacheDir: URL
    var activeSnapshotDir: URL?
    private(set) var activeBaseURL: String = primaryURL

    private let session: URLSession
    private let probeSession: URLSession

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.cacheDir = appSupport.appendingPathComponent("WebCache", isDirectory: true)

        let mainConfig = URLSessionConfiguration.default
        mainConfig.timeoutIntervalForRequest = 12
        mainConfig.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: mainConfig)

        let probeConfig = URLSessionConfiguration.ephemeral
        probeConfig.timeoutIntervalForRequest = 4.5
        probeConfig.timeoutIntervalForResource = 6
        self.probeSession = URLSession(configuration: probeConfig)

        ensureBundledAssets()
    }

    func ensureBundledAssets() {
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let indexFile = cacheDir.appendingPathComponent("index.html")
        if fm.fileExists(atPath: indexFile.path) { return }
        if let bundleURL = Bundle.main.resourceURL?.appendingPathComponent("Resources/web_cache", isDirectory: true),
           fm.fileExists(atPath: bundleURL.path) {
            copyContents(from: bundleURL, to: cacheDir)
        } else if let bundleURL = Bundle.main.resourceURL?.appendingPathComponent("web_cache", isDirectory: true),
                  fm.fileExists(atPath: bundleURL.path) {
            copyContents(from: bundleURL, to: cacheDir)
        }
    }

    private func copyContents(from src: URL, to dst: URL) {
        guard let enumerator = fm.enumerator(at: src, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for case let itemURL as URL in enumerator {
            let relPath = itemURL.path.replacingOccurrences(of: src.path + "/", with: "")
            let target = dst.appendingPathComponent(relPath)
            let isDir = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                try? fm.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.removeItem(at: target)
                try? fm.copyItem(at: itemURL, to: target)
            }
        }
    }

    func resolveActiveBaseURL(mode: WebSourceMode) async -> String {
        switch mode {
        case .primaryVercel:
            activeBaseURL = Self.primaryURL
            return Self.primaryURL
        case .chinaMirror:
            activeBaseURL = Self.mirrorURL
            return Self.mirrorURL
        case .auto:
            guard let url = URL(string: Self.primaryURL) else {
                activeBaseURL = Self.mirrorURL
                return Self.mirrorURL
            }
            var req = URLRequest(url: url)
            req.httpMethod = "HEAD"
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let (_, resp) = try? await probeSession.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...399).contains(http.statusCode) {
                activeBaseURL = Self.primaryURL
                return Self.primaryURL
            }
            activeBaseURL = Self.mirrorURL
            return Self.mirrorURL
        }
    }

    func probeOrigins() async -> [OriginProbeResult] {
        let targets = [
            (Self.primaryHost, Self.primaryURL),
            (Self.mirrorHost, Self.mirrorURL)
        ]
        return await withTaskGroup(of: OriginProbeResult.self) { group in
            for (host, urlStr) in targets {
                group.addTask {
                    guard let url = URL(string: urlStr) else {
                        return OriginProbeResult(host: host, url: urlStr, reachable: false, latencyMs: -1, httpCode: 0)
                    }
                    var req = URLRequest(url: url)
                    req.httpMethod = "HEAD"
                    req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
                    let start = Date()
                    do {
                        let (_, resp) = try await self.probeSession.data(for: req)
                        let ms = Int(Date().timeIntervalSince(start) * 1000)
                        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                        return OriginProbeResult(
                            host: host,
                            url: urlStr,
                            reachable: (200...399).contains(code),
                            latencyMs: ms,
                            httpCode: code
                        )
                    } catch {
                        return OriginProbeResult(host: host, url: urlStr, reachable: false, latencyMs: -1, httpCode: 0)
                    }
                }
            }
            var results: [OriginProbeResult] = []
            for await r in group { results.append(r) }
            return results.sorted { $0.host < $1.host }
        }
    }

    func checkForUpdate(mode: WebSourceMode) async -> WebUpdateCheckState {
        let origin = await resolveActiveBaseURL(mode: mode)
        guard let url = URL(string: origin) else {
            return .error("Invalid URL")
        }
        var req = URLRequest(url: url)
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return .error("HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)")
            }
            let remoteHTML = String(decoding: data, as: UTF8.self)
            let localURL = cacheDir.appendingPathComponent("index.html")
            let localHTML = (try? String(contentsOf: localURL, encoding: .utf8)) ?? ""
            let remoteSig = extractFingerprint(from: remoteHTML)
            let localSig = extractFingerprint(from: localHTML)
            return remoteSig == localSig
                ? .upToDate(originUrl: origin, buildId: remoteSig)
                : .updateAvailable(originUrl: origin, remoteBuildId: remoteSig)
        } catch {
            return .error(error.localizedDescription)
        }
    }

    private func extractFingerprint(from html: String) -> String {
        guard !html.isEmpty else { return "none" }
        let pattern = #"buildId["']?\s*[:=]\s*["']([A-Za-z0-9_-]{6,})["']|/_next/static/([A-Za-z0-9_-]{10,})/"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)) {
            for idx in 1...2 {
                if let range = Range(match.range(at: idx), in: html) {
                    return String(html[range])
                }
            }
        }
        let digest = SHA256.hash(data: Data(html.utf8))
        return digest.prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    func syncLatest(
        mode: WebSourceMode,
        onProgress: @Sendable (Double, String) -> Void
    ) async throws -> Int {
        let origin = await resolveActiveBaseURL(mode: mode)
        try Task.checkCancellation()
        onProgress(0.08, origin)

        guard let indexURL = URL(string: origin) else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: indexURL)
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (indexData, indexResp) = try await session.data(for: req)
        try Task.checkCancellation()

        guard let http = indexResp as? HTTPURLResponse, (200...299).contains(http.statusCode), !indexData.isEmpty else {
            if mode == .auto && origin == Self.primaryURL {
                return try await syncLatest(mode: .chinaMirror, onProgress: onProgress)
            }
            throw URLError(.badServerResponse)
        }

        let html = String(decoding: indexData, as: UTF8.self)
        let localIndex = cacheDir.appendingPathComponent("index.html")
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try indexData.write(to: localIndex, options: .atomic)
        var updatedCount = 1

        var assets = Set<String>([
            "/manifest.webmanifest",
            "/assets/elias-cutout.png",
            "/assets/elias-harbor.png",
            "/audio/beethoven-moonlight-1801.wav"
        ])
        let assetPattern = #"["'](/[^"'>\s]+\.(?:js|css|woff2|woff|ttf|png|jpg|jpeg|webp|svg|wav|mp3|webmanifest|json))["']"#
        if let regex = try? NSRegularExpression(pattern: assetPattern) {
            for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
                if let range = Range(match.range(at: 1), in: html) {
                    assets.insert(String(html[range]))
                }
            }
        }

        let sortedAssets = Array(assets).sorted()
        let total = max(1, sortedAssets.count)
        for (idx, path) in sortedAssets.enumerated() {
            try Task.checkCancellation()
            let progress = 0.2 + (0.78 * Double(idx + 1) / Double(total))
            onProgress(progress, "\(idx + 1)/\(total)")
            guard let assetURL = URL(string: origin + path) else { continue }
            var assetReq = URLRequest(url: assetURL)
            assetReq.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await session.data(for: assetReq),
               let aHttp = resp as? HTTPURLResponse,
               (200...299).contains(aHttp.statusCode),
               !data.isEmpty {
                let target = cacheDir.appendingPathComponent(String(path.dropFirst()))
                try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: target, options: .atomic)
                updatedCount += 1
            }
        }
        return updatedCount
    }

    func localResource(forPath rawPath: String, language: AppLanguage) -> (data: Data, mimeType: String)? {
        var clean = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean == "/" { clean = "/index.html" }
        let relative = clean.hasPrefix("/") ? String(clean.dropFirst()) : clean
        let mime = Self.mimeType(for: relative)

        if relative == "index.html" && language != .en {
            let langFile = "index_\(language.rawValue).html"
            if let data = readFirstExisting(relative: langFile) {
                return (data, mime)
            }
        }
        if let data = readFirstExisting(relative: relative) {
            return (data, mime)
        }
        return nil
    }

    private func readFirstExisting(relative: String) -> Data? {
        if let snapDir = activeSnapshotDir {
            let snapFile = snapDir.appendingPathComponent(relative)
            if let data = try? Data(contentsOf: snapFile), !data.isEmpty { return data }
        }
        let cachedFile = cacheDir.appendingPathComponent(relative)
        if let data = try? Data(contentsOf: cachedFile), !data.isEmpty { return data }

        if let res = Bundle.main.resourceURL {
            for prefix in ["Resources/web_cache", "web_cache"] {
                let bundled = res.appendingPathComponent(prefix).appendingPathComponent(relative)
                if let data = try? Data(contentsOf: bundled), !data.isEmpty { return data }
            }
        }
        return nil
    }

    func clearCache() {
        try? fm.removeItem(at: cacheDir)
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        ensureBundledAssets()
    }

    func cacheStats() -> (count: Int, bytes: Int64) {
        Self.directoryStats(at: activeSnapshotDir ?? cacheDir)
    }

    static func directoryStats(at dir: URL) -> (count: Int, bytes: Int64) {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else {
            return (0, 0)
        }
        var count = 0
        var total: Int64 = 0
        for case let url as URL in enumerator {
            guard let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  vals.isRegularFile == true else { continue }
            count += 1
            total += Int64(vals.fileSize ?? 0)
        }
        return (count, total)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func mimeType(for path: String) -> String {
        let lower = path.lowercased()
        if lower.hasSuffix(".html") || lower.hasSuffix(".htm") { return "text/html" }
        if lower.hasSuffix(".css") { return "text/css" }
        if lower.hasSuffix(".js") { return "application/javascript" }
        if lower.hasSuffix(".json") || lower.hasSuffix(".webmanifest") { return "application/json" }
        if lower.hasSuffix(".png") { return "image/png" }
        if lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") { return "image/jpeg" }
        if lower.hasSuffix(".webp") { return "image/webp" }
        if lower.hasSuffix(".svg") { return "image/svg+xml" }
        if lower.hasSuffix(".wav") { return "audio/wav" }
        if lower.hasSuffix(".mp3") { return "audio/mpeg" }
        if lower.hasSuffix(".woff2") { return "font/woff2" }
        if lower.hasSuffix(".woff") { return "font/woff" }
        if lower.hasSuffix(".ttf") { return "font/ttf" }
        return "application/octet-stream"
    }
}
