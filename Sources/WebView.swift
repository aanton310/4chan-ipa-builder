import SwiftUI
import UIKit
import WebKit

struct WebView: UIViewRepresentable {
    let url: URL
    @ObservedObject var downloadManager: VideoDownloadManager
    let onThemeChange: (Color, Bool) -> Void
    let onNavigationStateChange: (URL?, Bool) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let userContentController = WKUserContentController()
        userContentController.add(
            WeakScriptMessageHandler(delegate: context.coordinator),
            name: "themeColor"
        )
        userContentController.add(
            WeakScriptMessageHandler(delegate: context.coordinator),
            name: "downloadVideo"
        )
        userContentController.addUserScript(
            WKUserScript(
                source: Self.pageEnhancementScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        )

        let config = WKWebViewConfiguration()
        config.userContentController = userContentController
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1"

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator

        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(
            context.coordinator,
            action: #selector(Coordinator.handleRefresh(_:)),
            for: .valueChanged
        )
        webView.scrollView.refreshControl = refreshControl
        context.coordinator.attach(to: webView)

        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeServiceWorkerRegistrations
        ]
        WKWebsiteDataStore.default().removeData(ofTypes: cacheTypes, modifiedSince: .distantPast) {
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            webView.load(request)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(
            downloadManager: downloadManager,
            onThemeChange: onThemeChange,
            onNavigationStateChange: onNavigationStateChange
        )
    }

    private static let pageEnhancementScript = """
    (function() {
        var VIDEO_REGEX = /\\.(webm|mp4|mov|m4v)(\\?.*|#.*)?$/i;

        function ensureViewport() {
            var meta = document.querySelector('meta[name="viewport"]');
            if (!meta) {
                meta = document.createElement('meta');
                meta.name = 'viewport';
                document.head && document.head.appendChild(meta);
            }
            if (meta && !meta.content.includes('width=device-width')) {
                meta.content = 'width=device-width, initial-scale=1.0, maximum-scale=5.0';
            }
        }

        function reportTheme() {
            if (!document.body || !window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.themeColor) {
                return;
            }
            var bg = getComputedStyle(document.body).backgroundColor;
            if (!bg || bg === 'rgba(0, 0, 0, 0)' || bg === 'transparent') {
                bg = getComputedStyle(document.documentElement).backgroundColor;
            }
            window.webkit.messageHandlers.themeColor.postMessage(bg || 'rgb(255, 255, 238)');
        }

        function resolveURL(raw) {
            try {
                return new URL(raw, window.location.href).href;
            } catch (e) {
                return null;
            }
        }

        function extractExt(rawUrl) {
            var match = (rawUrl || '').match(/\\.(webm|mp4|mov|m4v)(?:\\?.*|#.*)?$/i);
            return match ? match[1].toUpperCase() : 'VIDEO';
        }

        function requestVideoDownload(rawUrl, suggestedName) {
            var absUrl = resolveURL(rawUrl);
            if (!absUrl) return;
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.downloadVideo) {
                window.webkit.messageHandlers.downloadVideo.postMessage({
                    url: absUrl,
                    filename: suggestedName || ''
                });
            }
        }

        function createDownloadButton(url, filename, label) {
            var btn = document.createElement('button');
            btn.type = 'button';
            btn.className = 'chan-video-dl-btn';
            btn.textContent = label || ('⬇ Descargar ' + extractExt(url));
            btn.setAttribute('aria-label', 'Descargar video');
            btn.style.cssText = 'display:inline-flex;align-items:center;gap:4px;padding:5px 11px;background:#117743;color:#fff;border:1px solid rgba(255,255,255,0.25);border-radius:14px;font-size:12px;font-weight:700;line-height:1.2;cursor:pointer;box-shadow:0 1px 3px rgba(0,0,0,0.2);';

            btn.addEventListener('click', function(e) {
                e.preventDefault();
                e.stopPropagation();
                requestVideoDownload(url, filename);
            }, true);
            return btn;
        }

        function enhanceVideoLinks() {
            var fileDivs = document.querySelectorAll('.file');
            for (var i = 0; i < fileDivs.length; i++) {
                var fileDiv = fileDivs[i];
                if (fileDiv.dataset.chanDlBound === '1') continue;

                var thumbLink = fileDiv.querySelector('a.fileThumb[href]');
                var textLink = fileDiv.querySelector('.fileText a[href]');
                var link = (thumbLink && VIDEO_REGEX.test(thumbLink.getAttribute('href') || '')) ? thumbLink : textLink;
                if (!link) continue;

                var href = link.getAttribute('href') || '';
                if (!VIDEO_REGEX.test(href)) continue;

                fileDiv.dataset.chanDlBound = '1';
                var suggested = (textLink && (textLink.getAttribute('download') || textLink.getAttribute('title') || textLink.textContent))
                    || link.getAttribute('download')
                    || link.getAttribute('title')
                    || '';

                var bar = document.createElement('div');
                bar.className = 'chan-dl-bar';
                bar.style.cssText = 'clear:both;display:block;padding:4px 5px 6px 5px;margin:2px 0;';
                bar.appendChild(createDownloadButton(href, suggested));
                fileDiv.appendChild(bar);
            }

            var videos = document.querySelectorAll('video');
            for (var j = 0; j < videos.length; j++) {
                var video = videos[j];
                if (video.dataset.chanDlVideoBound === '1') continue;
                var src = video.currentSrc || video.getAttribute('src') || '';
                if (!src) {
                    var sourceEl = video.querySelector('source[src]');
                    if (sourceEl) src = sourceEl.getAttribute('src') || '';
                }
                if (!src || !VIDEO_REGEX.test(src)) continue;

                var parent = video.parentElement;
                if (!parent || parent.closest('.file')) continue;
                video.dataset.chanDlVideoBound = '1';

                if (parent !== document.body && !parent.querySelector('.chan-video-dl-btn')) {
                    var bar2 = document.createElement('div');
                    bar2.className = 'chan-dl-bar';
                    bar2.style.cssText = 'clear:both;display:block;padding:6px 5px;';
                    bar2.appendChild(createDownloadButton(src, ''));
                    parent.appendChild(bar2);
                }
            }
        }

        window.__chanEnhance = function() {
            ensureViewport();
            reportTheme();
            enhanceVideoLinks();
        };

        window.__chanEnhance();
        window.addEventListener('load', window.__chanEnhance);

        if (typeof MutationObserver !== 'undefined') {
            var pendingRun = false;
            var scheduleUpdate = function() {
                if (pendingRun) return;
                pendingRun = true;
                setTimeout(function() {
                    pendingRun = false;
                    window.__chanEnhance();
                }, 250);
            };
            var observer = new MutationObserver(scheduleUpdate);
            if (document.documentElement) {
                observer.observe(document.documentElement, {
                    childList: true,
                    subtree: true
                });
            }
        }
    })();
    """

    final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
        weak var delegate: WKScriptMessageHandler?

        init(delegate: WKScriptMessageHandler) {
            self.delegate = delegate
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            delegate?.userContentController(userContentController, didReceive: message)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
        weak var webView: WKWebView?
        let downloadManager: VideoDownloadManager
        var onThemeChange: (Color, Bool) -> Void
        var onNavigationStateChange: (URL?, Bool) -> Void

        private var urlObservation: NSKeyValueObservation?
        private var canGoBackObservation: NSKeyValueObservation?
        private var goBackObserver: NSObjectProtocol?
        private var activeDownloads: [ObjectIdentifier: (tempURL: URL, filename: String)] = [:]

        init(
            downloadManager: VideoDownloadManager,
            onThemeChange: @escaping (Color, Bool) -> Void,
            onNavigationStateChange: @escaping (URL?, Bool) -> Void
        ) {
            self.downloadManager = downloadManager
            self.onThemeChange = onThemeChange
            self.onNavigationStateChange = onNavigationStateChange
        }

        deinit {
            if let goBackObserver {
                NotificationCenter.default.removeObserver(goBackObserver)
            }
        }

        func attach(to webView: WKWebView) {
            self.webView = webView
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                self?.notifyNavigationState(view)
            }
            canGoBackObservation = webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                self?.notifyNavigationState(view)
            }
            if let goBackObserver {
                NotificationCenter.default.removeObserver(goBackObserver)
            }
            goBackObserver = NotificationCenter.default.addObserver(
                forName: .chanWebViewGoBack,
                object: nil,
                queue: .main
            ) { [weak webView] _ in
                webView?.goBack()
            }
        }

        private func notifyNavigationState(_ webView: WKWebView) {
            let currentURL = webView.url
            let canGoBack = webView.canGoBack
            DispatchQueue.main.async {
                self.onNavigationStateChange(currentURL, canGoBack)
            }
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            if let current = webView?.url {
                webView?.load(URLRequest(url: current, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
            } else {
                webView?.reloadFromOrigin()
            }
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if message.name == "themeColor", let rawColor = message.body as? String {
                guard let (color, isDark) = Self.parseCSSColor(rawColor) else {
                    return
                }
                DispatchQueue.main.async {
                    self.onThemeChange(color, isDark)
                }
                return
            }

            if message.name == "downloadVideo",
               let payload = message.body as? [String: Any],
               let urlString = payload["url"] as? String,
               let url = URL(string: urlString) {
                let filename = payload["filename"] as? String
                downloadManager.download(
                    url: url,
                    suggestedFilename: filename,
                    cookieStore: webView?.configuration.websiteDataStore.httpCookieStore
                )
            }
        }

        private static func parseCSSColor(_ css: String) -> (Color, Bool)? {
            let trimmed = css.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let openIdx = trimmed.firstIndex(of: "("),
                  let closeIdx = trimmed.lastIndex(of: ")"),
                  openIdx < closeIdx else {
                return nil
            }
            let inner = trimmed[trimmed.index(after: openIdx)..<closeIdx]
            let parts = inner
                .split(separator: ",")
                .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count >= 3 else {
                return nil
            }
            if parts.count >= 4, parts[3] <= 0.01 {
                return nil
            }

            let r = min(max(parts[0] / 255.0, 0), 1)
            let g = min(max(parts[1] / 255.0, 0), 1)
            let b = min(max(parts[2] / 255.0, 0), 1)
            let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
            return (Color(red: r, green: g, blue: b), luminance < 0.5)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
            notifyNavigationState(webView)
            webView.evaluateJavaScript("window.__chanEnhance && window.__chanEnhance();")
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            if let current = webView.url {
                webView.load(URLRequest(url: current, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
            } else {
                webView.reloadFromOrigin()
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }

            guard let targetURL = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let scheme = targetURL.scheme?.lowercased() ?? ""
            if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" {
                UIApplication.shared.open(targetURL)
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            navigationAction: WKNavigationAction,
            didBecome download: WKDownload
        ) {
            download.delegate = self
        }

        func webView(
            _ webView: WKWebView,
            navigationResponse: WKNavigationResponse,
            didBecome download: WKDownload
        ) {
            download.delegate = self
        }

        func download(
            _ download: WKDownload,
            decideDestinationUsing response: URLResponse,
            suggestedFilename: String,
            completionHandler: @escaping (URL?) -> Void
        ) {
            let safeName = VideoDownloadManager.sanitizeFilename(suggestedFilename, fallbackURL: response.url)
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + "_" + safeName)
            activeDownloads[ObjectIdentifier(download)] = (dest, safeName)
            completionHandler(dest)
        }

        func downloadDidFinish(_ download: WKDownload) {
            guard let info = activeDownloads.removeValue(forKey: ObjectIdentifier(download)) else {
                return
            }
            downloadManager.handleDownloadedFile(at: info.tempURL, preferredFilename: info.filename)
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            activeDownloads.removeValue(forKey: ObjectIdentifier(download))
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                completionHandler()
            })
            presentAlert(alert, onUnavailable: completionHandler)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in
                completionHandler(false)
            })
            alert.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in
                completionHandler(true)
            })
            presentAlert(alert) {
                completionHandler(false)
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { textField in
                textField.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in
                completionHandler(nil)
            })
            alert.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            presentAlert(alert) {
                completionHandler(nil)
            }
        }

        private func presentAlert(_ alert: UIAlertController, onUnavailable: () -> Void) {
            let keyWindow = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
            guard var topController = keyWindow?.rootViewController else {
                onUnavailable()
                return
            }
            while let presented = topController.presentedViewController {
                topController = presented
            }
            topController.present(alert, animated: true)
        }
    }
}
