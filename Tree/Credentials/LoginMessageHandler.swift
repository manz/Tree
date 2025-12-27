//
//  LoginMessageHandler.swift
//  Tree
//
//  Created by Claude on 25/12/2025.
//

import Foundation
import WebKit

/// Handles login form messages from injected JavaScript
/// This is a singleton per WebView to avoid duplicate registration issues
@MainActor
final class LoginMessageHandler: NSObject, WKScriptMessageHandler {
    /// Callbacks for credential capture
    var onCredentialsCaptured: ((String, String, String) -> Void)?  // host, username, password
    var onLoginFormDetected: ((String) -> Void)?  // host

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == "loginCapture",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "credentials":
            if let host = body["host"] as? String,
               let username = body["username"] as? String,
               let password = body["password"] as? String {
                print("[LoginMessageHandler] Captured credentials for \(host)")
                onCredentialsCaptured?(host, username, password)
            }
        case "formDetected":
            if let host = body["host"] as? String {
                print("[LoginMessageHandler] Login form detected on \(host)")
                onLoginFormDetected?(host)
            }
        default:
            break
        }
    }
}

/// Extension to track message handler registration on WebView
extension WKWebView {
    private static var loginHandlerKey: UInt8 = 0

    var loginMessageHandler: LoginMessageHandler? {
        get {
            objc_getAssociatedObject(self, &Self.loginHandlerKey) as? LoginMessageHandler
        }
        set {
            objc_setAssociatedObject(self, &Self.loginHandlerKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    /// Registers login message handler if not already registered
    func registerLoginHandlerIfNeeded() -> LoginMessageHandler {
        if let existing = loginMessageHandler {
            return existing
        }

        let handler = LoginMessageHandler()
        configuration.userContentController.add(handler, name: "loginCapture")
        loginMessageHandler = handler
        return handler
    }
}
