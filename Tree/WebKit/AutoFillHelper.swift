//
//  AutoFillHelper.swift
//  Tree
//

import Foundation
import WebKit

/// Helpers for enabling iCloud Keychain AutoFill in WKWebView
enum AutoFillHelper {

    /// JavaScript that detects password/username field focus and ensures macOS AutoFill is triggered
    static let focusDetectionScript = """
    (function() {
        'use strict';

        // Track focused credential fields to trigger AutoFill
        function notifyPasswordFieldFocus(element) {
            // Force the element to be recognized as a credential field
            if (element.type === 'password' ||
                element.autocomplete === 'current-password' ||
                element.autocomplete === 'new-password') {
                // Ensure the field has proper attributes for AutoFill
                if (!element.autocomplete || element.autocomplete === 'off') {
                    element.autocomplete = 'current-password';
                }
                element.setAttribute('data-lpignore', 'false');
            }

            if (element.type === 'text' || element.type === 'email') {
                if (element.autocomplete === 'username' ||
                    element.autocomplete === 'email' ||
                    element.name === 'username' ||
                    element.name === 'email' ||
                    element.name === 'login' ||
                    element.id === 'username' ||
                    element.id === 'email' ||
                    element.id === 'login') {
                    if (!element.autocomplete || element.autocomplete === 'off') {
                        element.autocomplete = 'username';
                    }
                }
            }
        }

        // Monitor all focus events on credential-like inputs
        document.addEventListener('focusin', function(e) {
            const el = e.target;
            if (el.tagName === 'INPUT') {
                notifyPasswordFieldFocus(el);
            }
        }, true);

        // Also scan existing inputs on page load
        function scanInputs() {
            const inputs = document.querySelectorAll('input[type="password"], input[type="text"], input[type="email"]');
            inputs.forEach(function(input) {
                // Fix autocomplete="off" which blocks AutoFill
                if (input.autocomplete === 'off') {
                    if (input.type === 'password') {
                        input.autocomplete = 'current-password';
                    } else if (input.name?.includes('user') || input.name?.includes('email') || input.name?.includes('login')) {
                        input.autocomplete = 'username';
                    }
                }
            });
        }

        // Run on load and after dynamic content
        scanInputs();

        // Observe for dynamically added forms
        const observer = new MutationObserver(function(mutations) {
            for (const mutation of mutations) {
                if (mutation.addedNodes.length > 0) {
                    scanInputs();
                    break;
                }
            }
        });

        observer.observe(document.body, { childList: true, subtree: true });
    })();
    """
}
