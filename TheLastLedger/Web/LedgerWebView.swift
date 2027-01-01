import SwiftUI
import WebKit

struct LedgerWebView: UIViewRepresentable {
    @Bindable var model: LedgerAppModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = model.autoplayAudio ? [] : .all

        let schemeHandler = LedgerSchemeHandler(
            cacheService: model.cacheService,
            languageProvider: { model.language }
        )
        config.setURLSchemeHandler(schemeHandler, forURLScheme: LedgerSchemeHandler.scheme)

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "ledgerTranslate")
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground

        model.attachWebView(webView)
        context.coordinator.loadCurrentSource(in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReloadToken != model.reloadToken {
            context.coordinator.lastReloadToken = model.reloadToken
            context.coordinator.loadCurrentSource(in: webView)
        }
        if context.coordinator.lastHookToken != model.hookToken {
            context.coordinator.lastHookToken = model.hookToken
            context.coordinator.injectTranslationHook(in: webView)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "ledgerTranslate")
        webView.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let model: LedgerAppModel
        var lastReloadToken = 0
        var lastHookToken = 0

        init(model: LedgerAppModel) {
            self.model = model
        }

        func loadCurrentSource(in webView: WKWebView) {
            let urlString: String
            if model.webLoadMode == .liveOnline {
                urlString = model.activeBaseURL
            } else {
                urlString = LedgerSchemeHandler.baseURLString
            }
            guard let url = URL(string: urlString) else { return }
            webView.load(URLRequest(url: url))
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let host = (url.host ?? "").lowercased()
            let scheme = (url.scheme ?? "").lowercased()
            let isInternal = scheme == LedgerSchemeHandler.scheme ||
                scheme == "about" ||
                host.contains(LedgerCacheService.primaryHost) ||
                host.contains(LedgerCacheService.mirrorHost)
            if isInternal {
                decisionHandler(.allow)
            } else {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            injectTranslationHook(in: webView)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            model.isPageLoading = true
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            model.isPageLoading = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            model.isPageLoading = false
            if let url = URL(string: LedgerSchemeHandler.baseURLString), model.webLoadMode == .liveOnline {
                webView.load(URLRequest(url: url))
            }
        }

        func injectTranslationHook(in webView: WKWebView) {
            guard model.isTranslationEnabled, model.language != .en, model.translationEngine != .off else {
                model.translationStatus = nil
                return
            }
            let dictJSON = model.translator.mergedDictionaryJSON(for: model.language)
            let isDual = model.bilingualMode == .dual ? "true" : "false"
            let allowOnline = model.translationEngine == .builtin ? "false" : "true"
            let script = """
            (function() {
                var dict = \(dictJSON);
                var isDual = \(isDual);
                var allowOnline = \(allowOnline);
                var pending = {};
                var sent = {};
                var batchTimer = null;

                function hasCJK(s) { return /[\\u4e00-\\u9fff]/.test(s); }
                function needsOnline(s) {
                    if (!s || s.length < 2 || s.length > 1200) return false;
                    if (hasCJK(s)) return false;
                    return /[A-Za-z]{2,}/.test(s);
                }
                function lookup(s) {
                    if (!s) return null;
                    if (Object.prototype.hasOwnProperty.call(dict, s)) return dict[s];
                    var trimmed = s.trim();
                    if (Object.prototype.hasOwnProperty.call(dict, trimmed)) return dict[trimmed];
                    if (trimmed.indexOf(' · ') !== -1) {
                        var parts = trimmed.split(' · ');
                        var out = [];
                        var hit = false;
                        for (var i = 0; i < parts.length; i++) {
                            var p = parts[i].trim();
                            if (Object.prototype.hasOwnProperty.call(dict, p)) {
                                out.push(dict[p]);
                                hit = true;
                            } else {
                                out.push(parts[i]);
                            }
                        }
                        if (hit) return out.join(' · ');
                    }
                    return null;
                }
                function fmt(orig, trans) {
                    if (isDual && trans !== orig) return trans + ' (' + orig + ')';
                    return trans;
                }
                function flush() {
                    batchTimer = null;
                    if (!allowOnline || !window.webkit || !window.webkit.messageHandlers.ledgerTranslate) return;
                    var list = Object.keys(pending);
                    if (!list.length) return;
                    list.forEach(function(k) { sent[k] = true; });
                    pending = {};
                    for (var i = 0; i < list.length; i += 25) {
                        window.webkit.messageHandlers.ledgerTranslate.postMessage({ texts: list.slice(i, i + 25) });
                    }
                }
                function queue(text) {
                    if (!allowOnline || sent[text] || pending[text]) return;
                    pending[text] = true;
                    if (!batchTimer) batchTimer = setTimeout(flush, 220);
                }
                function walk(root) {
                    if (!root) return;
                    var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
                    var node;
                    while ((node = walker.nextNode())) {
                        var p = node.parentNode;
                        if (!p) continue;
                        var tag = (p.nodeName || '').toUpperCase();
                        if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'CODE' || tag === 'TEXTAREA') continue;
                        var raw = node.nodeValue;
                        if (!raw) continue;
                        var t = raw.trim();
                        if (t.length < 2) continue;
                        var tr = lookup(t);
                        if (tr && tr !== t) {
                            node.nodeValue = raw.replace(t, fmt(t, tr));
                        } else if (needsOnline(t)) {
                            queue(t);
                        }
                    }
                    var titled = root.querySelectorAll ? root.querySelectorAll('[title]') : [];
                    for (var j = 0; j < titled.length; j++) {
                        var el = titled[j];
                        var tv = (el.getAttribute('title') || '').trim();
                        if (!tv || tv === 'Chinese support') continue;
                        var ttr = lookup(tv);
                        if (ttr && ttr !== tv) el.setAttribute('title', ttr);
                    }
                }
                window.__applyIOSLedgerTranslations = function(mapObj) {
                    if (!mapObj) return;
                    Object.keys(mapObj).forEach(function(k) {
                        if (mapObj[k]) dict[k] = mapObj[k];
                    });
                    walk(document.body);
                };
                walk(document.body);
                if (window.__ledgerObserver) {
                    try { window.__ledgerObserver.disconnect(); } catch (e) {}
                }
                if (typeof MutationObserver !== 'undefined') {
                    var timer = null;
                    window.__ledgerObserver = new MutationObserver(function() {
                        if (timer) return;
                        timer = setTimeout(function() {
                            timer = null;
                            walk(document.body);
                        }, 160);
                    });
                    window.__ledgerObserver.observe(document.body, { childList: true, subtree: true });
                }
            })();
            """
            webView.evaluateJavaScript(script, completionHandler: nil)
            model.translationStatus = "BUILTIN"
        }

        nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "ledgerTranslate",
                  let body = message.body as? [String: Any],
                  let texts = body["texts"] as? [String],
                  !texts.isEmpty else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let result = await self.model.translator.translateBatch(
                    texts: texts,
                    targetLanguage: self.model.language,
                    engine: self.model.translationEngine,
                    deepLxUrl: self.model.customDeepLxUrl
                )
                guard !result.translations.isEmpty,
                      let data = try? JSONSerialization.data(withJSONObject: result.translations),
                      let json = String(data: data, encoding: .utf8) else { return }
                self.model.translationStatus = result.activeEngine
                self.model.evaluateJS("if (window.__applyIOSLedgerTranslations) window.__applyIOSLedgerTranslations(\(json));")
            }
        }
    }
}
