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

    init(
        webView: WKWebView,
        onTitleChange: @escaping (String) -> Void,
        onURLChange: @escaping (URL?) -> Void,
        onCreateChild: @escaping (URL) -> Void,
        onFaviconChange: @escaping (Data?) -> Void,
        onNavigationStateChange: ((Bool, Bool) -> Void)? = nil,
        onCredentialsCaptured: ((String, String, String) -> Void)? = nil,
        onLoginFormDetected: ((String) -> Void)? = nil,
        onBecameActive: (() -> Void)? = nil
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

        // Monitor for Cmd+Opt+I to open inspector
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains([.command, .option]) && event.charactersIgnoringModifiers == "i" {
                context.coordinator.openInspector()
                return nil
            }
            return event
        }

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
            onLoginFormDetected: onLoginFormDetected
        )
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var onTitleChange: (String) -> Void
        var onURLChange: (URL?) -> Void
        var onCreateChild: (URL) -> Void
        var onFaviconChange: (Data?) -> Void
        var onNavigationStateChange: ((Bool, Bool) -> Void)?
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
            onLoginFormDetected: ((String) -> Void)?
        ) {
            self.onTitleChange = onTitleChange
            self.onURLChange = onURLChange
            self.onCreateChild = onCreateChild
            self.onFaviconChange = onFaviconChange
            self.onNavigationStateChange = onNavigationStateChange
            super.init()
        }

        func openInspector() {
            guard let webView = webViewRef else { return }

            // Try multiple approaches to open inspector

            // 1. Standard WebKit action through responder chain
            let showInspector = NSSelectorFromString("showWebInspector:")
            if webView.responds(to: showInspector) {
                webView.perform(showInspector, with: nil)
                return
            }

            // 2. Try _inspector.show()
            let inspectorSelector = NSSelectorFromString("_inspector")
            if webView.responds(to: inspectorSelector),
               let inspector = webView.perform(inspectorSelector)?.takeUnretainedValue() {
                let showSelector = NSSelectorFromString("show")
                if inspector.responds(to: showSelector) {
                    _ = inspector.perform(showSelector)
                    return
                }
            }

            // 3. Try via NSApp
            NSApp.sendAction(NSSelectorFromString("showWebInspector:"), to: nil, from: webView)
        }

        func setupObservers(for webView: WKWebView) {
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
            // Check for Cmd+Click to branch
            if navigationAction.navigationType == .linkActivated,
               navigationAction.modifierFlags.contains(.command),
               let url = navigationAction.request.url {
                // Cmd+Click: Create child node instead of navigating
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

    private var windowObservation: NSObjectProtocol?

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

        // Remove old observer
        if let obs = windowObservation {
            NotificationCenter.default.removeObserver(obs)
            windowObservation = nil
        }

        // Add new observer for window's first responder changes
        guard let window = self.window else { return }

        windowObservation = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            self?.checkFirstResponder()
        }

        // Also observe when first responder changes within the window
        // We do this by checking on mouse down
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // When mouse down happens in our view hierarchy, we're becoming active
        onBecameActive?()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Let the WebView handle all events, but trigger our callback first
        let result = super.hitTest(point)
        if result != nil && result != self {
            // Click is going to a subview (the webview or its children)
            DispatchQueue.main.async { [weak self] in
                self?.onBecameActive?()
            }
        }
        return result
    }

    private func checkFirstResponder() {
        guard let window = self.window else { return }
        // Check if the first responder is within our webview hierarchy
        var responder = window.firstResponder
        while let current = responder {
            if current === webView {
                onBecameActive?()
                return
            }
            responder = current.nextResponder
        }
    }

    deinit {
        if let obs = windowObservation {
            NotificationCenter.default.removeObserver(obs)
        }
    }
}
