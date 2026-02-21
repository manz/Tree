//
//  WebKitView.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import WebKit

struct WebKitView: NSViewRepresentable {
    let webView: WKWebView
    let onTitleChange: (String) -> Void
    let onURLChange: (URL?) -> Void
    let onCreateChild: (URL) -> Void
    let onFaviconChange: (Data?) -> Void
    let onNavigationStateChange: ((Bool, Bool) -> Void)?  // canGoBack, canGoForward
    let onCredentialsCaptured: ((String, String, String) -> Void)?  // host, username, password
    let onLoginFormDetected: ((String) -> Void)?  // host
    let onBecameActive: (() -> Void)?  // Called when WebView gains focus
    let alwaysBranch: Bool  // When true, all link clicks create child nodes (focus mode)

    init(
        webView: WKWebView,
        onTitleChange: @escaping (String) -> Void,
        onURLChange: @escaping (URL?) -> Void,
        onCreateChild: @escaping (URL) -> Void,
        onFaviconChange: @escaping (Data?) -> Void,
        onNavigationStateChange: ((Bool, Bool) -> Void)? = nil,
        onCredentialsCaptured: ((String, String, String) -> Void)? = nil,
        onLoginFormDetected: ((String) -> Void)? = nil,
        onBecameActive: (() -> Void)? = nil,
        alwaysBranch: Bool = false
    ) {
        self.webView = webView
        self.onTitleChange = onTitleChange
        self.onURLChange = onURLChange
        self.onCreateChild = onCreateChild
        self.onFaviconChange = onFaviconChange
        self.onNavigationStateChange = onNavigationStateChange
        self.onCredentialsCaptured = onCredentialsCaptured
        self.onLoginFormDetected = onLoginFormDetected
        self.onBecameActive = onBecameActive
        self.alwaysBranch = alwaysBranch
    }

    func makeNSView(context: Context) -> WebViewContainer {
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webViewRef = webView

        // Set up observers immediately for navigation state
        context.coordinator.setupObservers(for: webView)

        // Register login message handler (once per WebView)
        let handler = webView.registerLoginHandlerIfNeeded()
        handler.onCredentialsCaptured = onCredentialsCaptured
        handler.onLoginFormDetected = onLoginFormDetected

        // Wrap in container that monitors focus
        let container = WebViewContainer(webView: webView)
        container.onBecameActive = onBecameActive
        context.coordinator.containerRef = container
        return container
    }

    func updateNSView(_ nsView: WebViewContainer, context: Context) {
        context.coordinator.onTitleChange = onTitleChange
        context.coordinator.onURLChange = onURLChange
        context.coordinator.onCreateChild = onCreateChild
        context.coordinator.onFaviconChange = onFaviconChange
        context.coordinator.onNavigationStateChange = onNavigationStateChange
        context.coordinator.alwaysBranch = alwaysBranch

        // Update focus callback
        nsView.onBecameActive = onBecameActive

        // Update login handler callbacks
        if let handler = nsView.webView.loginMessageHandler {
            handler.onCredentialsCaptured = onCredentialsCaptured
            handler.onLoginFormDetected = onLoginFormDetected
        }

        // Ensure delegates are set (in case webView was reused)
        if nsView.webView.navigationDelegate == nil {
            nsView.webView.navigationDelegate = context.coordinator
        }
        if nsView.webView.uiDelegate == nil {
            nsView.webView.uiDelegate = context.coordinator
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onTitleChange: onTitleChange,
            onURLChange: onURLChange,
            onCreateChild: onCreateChild,
            onFaviconChange: onFaviconChange,
            onNavigationStateChange: onNavigationStateChange,
            onCredentialsCaptured: onCredentialsCaptured,
            onLoginFormDetected: onLoginFormDetected,
            alwaysBranch: alwaysBranch
        )
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var onTitleChange: (String) -> Void
        var onURLChange: (URL?) -> Void
        var onCreateChild: (URL) -> Void
        var onFaviconChange: (Data?) -> Void
        var onNavigationStateChange: ((Bool, Bool) -> Void)?
        var alwaysBranch: Bool
        weak var webViewRef: WKWebView?
        weak var containerRef: WebViewContainer?

        private var titleObservation: NSKeyValueObservation?
        private var urlObservation: NSKeyValueObservation?
        private var canGoBackObservation: NSKeyValueObservation?
        private var canGoForwardObservation: NSKeyValueObservation?

        init(
            onTitleChange: @escaping (String) -> Void,
            onURLChange: @escaping (URL?) -> Void,
            onCreateChild: @escaping (URL) -> Void,
            onFaviconChange: @escaping (Data?) -> Void,
            onNavigationStateChange: ((Bool, Bool) -> Void)?,
            onCredentialsCaptured: ((String, String, String) -> Void)?,
            onLoginFormDetected: ((String) -> Void)?,
            alwaysBranch: Bool
        ) {
            self.onTitleChange = onTitleChange
            self.onURLChange = onURLChange
            self.onCreateChild = onCreateChild
            self.onFaviconChange = onFaviconChange
            self.onNavigationStateChange = onNavigationStateChange
            self.alwaysBranch = alwaysBranch
            super.init()
        }

        func setupObservers(for webView: WKWebView) {
            // Invalidate existing observers before creating new ones to prevent duplicates
            titleObservation?.invalidate()
            urlObservation?.invalidate()
            canGoBackObservation?.invalidate()
            canGoForwardObservation?.invalidate()

            titleObservation = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
                guard let self else { return }
                let handler = self.onTitleChange
                let title = webView.title ?? "Untitled"
                Task { @MainActor in
                    handler(title)
                }
            }

            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                guard let self else { return }
                let handler = self.onURLChange
                let url = webView.url
                Task { @MainActor in
                    handler(url)
                }
            }

            canGoBackObservation = webView.observe(\.canGoBack, options: [.new, .initial]) { [weak self] webView, _ in
                guard let self else { return }
                let handler = self.onNavigationStateChange
                let canGoBack = webView.canGoBack
                let canGoForward = webView.canGoForward
                Task { @MainActor in
                    handler?(canGoBack, canGoForward)
                }
            }

            canGoForwardObservation = webView.observe(\.canGoForward, options: [.new, .initial]) { [weak self] webView, _ in
                guard let self else { return }
                let handler = self.onNavigationStateChange
                let canGoBack = webView.canGoBack
                let canGoForward = webView.canGoForward
                Task { @MainActor in
                    handler?(canGoBack, canGoForward)
                }
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            let currentURL = webView.url
            let requestURL = navigationAction.request.url
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? false
            // Check if this navigation was triggered from within the page (user clicked something)
            let hasSourceFrame = navigationAction.sourceFrame != nil

            // Only intercept main frame navigations
            guard isMainFrame else {
                decisionHandler(.allow)
                return
            }

            // Check for Cmd+Click - always branch for link activations
            if navigationAction.navigationType == .linkActivated,
               navigationAction.modifierFlags.contains(.command),
               let url = requestURL {
                onCreateChild(url)
                decisionHandler(.cancel)
                return
            }

            // When alwaysBranch is enabled (pinned node), branch on user-initiated navigations
            // Only branch if:
            // - alwaysBranch is true (pinned node)
            // - There's already a page loaded (currentURL exists)
            // - The navigation has a source frame (user clicked something on the page)
            // - It's a link click or JS navigation
            // - The URL is different from current
            if alwaysBranch,
               let url = requestURL,
               let current = currentURL,
               hasSourceFrame,
               url.absoluteString != current.absoluteString,
               navigationAction.navigationType == .linkActivated || navigationAction.navigationType == .other {
                // Skip same-page anchors
                if url.host == current.host && url.path == current.path && url.fragment != nil {
                    decisionHandler(.allow)
                    return
                }
                onCreateChild(url)
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            setupObservers(for: webView)
            onTitleChange(webView.title ?? "Untitled")
            onURLChange(webView.url)
            fetchFavicon(from: webView)
            injectLoginDetectionScript(into: webView)
        }

        /// Handle authentication challenges including credential AutoFill
        func webView(
            _ webView: WKWebView,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            let method = challenge.protectionSpace.authenticationMethod

            switch method {
            case NSURLAuthenticationMethodServerTrust:
                // Handle SSL/TLS - trust valid certificates
                if let serverTrust = challenge.protectionSpace.serverTrust {
                    let credential = URLCredential(trust: serverTrust)
                    completionHandler(.useCredential, credential)
                } else {
                    completionHandler(.performDefaultHandling, nil)
                }

            case NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest:
                // HTTP Basic/Digest auth - let system handle (shows password dialog)
                completionHandler(.performDefaultHandling, nil)

            case NSURLAuthenticationMethodHTMLForm:
                // HTML form auth - this is where iCloud Keychain AutoFill kicks in
                // Let the system handle it to trigger the Keychain prompt
                completionHandler(.performDefaultHandling, nil)

            default:
                // For other methods, use default handling
                completionHandler(.performDefaultHandling, nil)
            }
        }

        private func injectLoginDetectionScript(into webView: WKWebView) {
            webView.evaluateJavaScript(LoginFormScript.detectAndCapture) { _, error in
                if let error = error {
                    print("[WebKitView] Failed to inject login script: \(error)")
                }
            }
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            onURLChange(webView.url)
        }

        private func fetchFavicon(from webView: WKWebView) {
            let script = """
            (function() {
                var links = document.querySelectorAll('link[rel*="icon"]');
                if (links.length > 0) {
                    return links[0].href;
                }
                return window.location.origin + '/favicon.ico';
            })();
            """

            webView.evaluateJavaScript(script) { [weak self] result, error in
                guard let urlString = result as? String,
                      let url = URL(string: urlString) else {
                    return
                }

                Task {
                    do {
                        let (data, _) = try await URLSession.shared.data(from: url)
                        await MainActor.run {
                            self?.onFaviconChange(data)
                        }
                    } catch {
                        // Favicon fetch failed, not critical
                    }
                }
            }
        }

        // MARK: - WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // CRITICAL: Intercept new window requests (Cmd+Click) and create a child node
            if let url = navigationAction.request.url {
                onCreateChild(url)
            }
            // Return nil to prevent native window creation
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runOpenPanelWith parameters: WKOpenPanelParameters,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping ([URL]?) -> Void
        ) {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.canChooseDirectories = parameters.allowsDirectories

            panel.begin { response in
                if response == .OK {
                    completionHandler(panel.urls)
                } else {
                    completionHandler(nil)
                }
            }
        }
    }
}

// MARK: - WebView Container for Focus Detection

/// Container view that wraps WKWebView and monitors focus changes
final class WebViewContainer: NSView {
    let webView: WKWebView
    var onBecameActive: (() -> Void)?

    private var mouseDownMonitor: Any?

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)

        // Add WebView as subview
        webView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        // Remove old monitor
        if let monitor = mouseDownMonitor {
            NSEvent.removeMonitor(monitor)
            mouseDownMonitor = nil
        }

        guard self.window != nil else { return }

        // Monitor mouse down events to detect clicks in our view
        mouseDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleMouseDown(event)
            return event
        }
    }

    private func handleMouseDown(_ event: NSEvent) {
        guard let window = self.window else { return }

        // Convert event location to our coordinate system
        let locationInWindow = event.locationInWindow
        let locationInSelf = convert(locationInWindow, from: nil)

        // Check if click is within our bounds
        if bounds.contains(locationInSelf) {
            onBecameActive?()
        }
    }

    deinit {
        if let monitor = mouseDownMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
