import Foundation
import WebKit

/// Custom WKURLSchemeHandler (`ledger://the-last-ledger.vercel.app/...`) allowing full offline
/// Next.js chunk fetching, audio playback, and persistent localStorage without file:// limits.
final class LedgerSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "ledger"
    static let baseURLString = "\(scheme)://\(LedgerCacheService.primaryHost)/"

    private let cacheService: LedgerCacheService
    private let languageProvider: () -> AppLanguage

    init(cacheService: LedgerCacheService, languageProvider: @escaping () -> AppLanguage) {
        self.cacheService = cacheService
        self.languageProvider = languageProvider
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        let path = url.path.isEmpty ? "/" : url.path

        if path == "/api/elias" {
            let body = Data(#"{"error":"Offline mode active."}"#.utf8)
            finish(task: urlSchemeTask, url: url, data: body, mimeType: "application/json")
            return
        }
        if path == "/api/feedback" {
            let body = Data(#"{"status":"recorded_offline"}"#.utf8)
            finish(task: urlSchemeTask, url: url, data: body, mimeType: "application/json")
            return
        }

        if let resource = cacheService.localResource(forPath: path, language: languageProvider()) {
            finish(task: urlSchemeTask, url: url, data: resource.data, mimeType: resource.mimeType)
            return
        }

        if let fallback = URL(string: "\(LedgerCacheService.primaryURL)\(path)") {
            Task {
                do {
                    let (data, resp) = try await URLSession.shared.data(from: fallback)
                    let mime = (resp as? HTTPURLResponse)?.mimeType ?? LedgerCacheService.mimeType(for: path)
                    await MainActor.run {
                        self.finish(task: urlSchemeTask, url: url, data: data, mimeType: mime)
                    }
                } catch {
                    await MainActor.run {
                        urlSchemeTask.didFailWithError(error)
                    }
                }
            }
            return
        }
        urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private func finish(task: WKURLSchemeTask, url: URL, data: Data, mimeType: String) {
        let isText = mimeType.hasPrefix("text/") || mimeType.contains("json") || mimeType.contains("javascript")
        var headers: [String: String] = [
            "Content-Type": isText ? "\(mimeType); charset=utf-8" : mimeType,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=31536000"
        ]
        if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) {
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        } else {
            headers.removeAll()
            task.didFailWithError(URLError(.cannotParseResponse))
        }
    }
}
