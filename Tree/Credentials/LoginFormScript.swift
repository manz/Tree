//
//  LoginFormScript.swift
//  Tree
//
//  Created by Claude on 25/12/2025.
//

import Foundation

/// JavaScript for detecting and handling login forms
enum LoginFormScript {

    /// Script to detect login forms and capture submissions
    static let detectAndCapture = """
    (function() {
        // Prevent duplicate injection
        if (window.__treeLoginDetectorActive) return;
        window.__treeLoginDetectorActive = true;

        // Find password fields
        function findPasswordFields() {
            return document.querySelectorAll('input[type="password"]');
        }

        // Find associated username field for a password field
        function findUsernameField(passwordField) {
            const form = passwordField.closest('form');
            const candidates = [];

            // Look in the same form first
            if (form) {
                const inputs = form.querySelectorAll('input[type="text"], input[type="email"], input:not([type])');
                inputs.forEach(input => {
                    // Skip hidden/submit/button inputs
                    if (input.type === 'hidden' || input.type === 'submit' || input.type === 'button') return;
                    candidates.push(input);
                });
            }

            // If no form, look nearby in DOM
            if (candidates.length === 0) {
                const parent = passwordField.parentElement?.parentElement?.parentElement || document.body;
                const inputs = parent.querySelectorAll('input[type="text"], input[type="email"]');
                inputs.forEach(input => candidates.push(input));
            }

            // Return the last candidate before the password field (usually the username)
            let usernameField = null;
            for (const candidate of candidates) {
                if (candidate.compareDocumentPosition(passwordField) & Node.DOCUMENT_POSITION_FOLLOWING) {
                    usernameField = candidate;
                }
            }

            return usernameField || candidates[0];
        }

        // Capture credentials from a form
        function captureCredentials(passwordField) {
            const usernameField = findUsernameField(passwordField);
            const username = usernameField?.value || '';
            const password = passwordField.value || '';

            if (username && password) {
                window.webkit.messageHandlers.loginCapture.postMessage({
                    type: 'credentials',
                    host: window.location.host,
                    url: window.location.href,
                    username: username,
                    password: password
                });
            }
        }

        // Hook into form submissions
        function hookFormSubmit(form) {
            if (form.__treeHooked) return;
            form.__treeHooked = true;

            form.addEventListener('submit', function(e) {
                const passwordFields = form.querySelectorAll('input[type="password"]');
                passwordFields.forEach(pf => captureCredentials(pf));
            });
        }

        // Hook into button clicks that might submit
        function hookButtons() {
            document.querySelectorAll('button[type="submit"], input[type="submit"], button:not([type])').forEach(btn => {
                if (btn.__treeHooked) return;
                btn.__treeHooked = true;

                btn.addEventListener('click', function() {
                    // Small delay to let form values update
                    setTimeout(() => {
                        findPasswordFields().forEach(pf => {
                            if (pf.value) captureCredentials(pf);
                        });
                    }, 100);
                });
            });
        }

        // Hook password fields for Enter key
        function hookPasswordFields() {
            findPasswordFields().forEach(pf => {
                if (pf.__treeHooked) return;
                pf.__treeHooked = true;

                pf.addEventListener('keydown', function(e) {
                    if (e.key === 'Enter') {
                        captureCredentials(pf);
                    }
                });
            });
        }

        // Initial setup
        function setup() {
            // Hook all forms with password fields
            findPasswordFields().forEach(pf => {
                const form = pf.closest('form');
                if (form) hookFormSubmit(form);
            });

            hookPasswordFields();
            hookButtons();

            // Notify that we found login forms
            const hasLoginForm = findPasswordFields().length > 0;
            if (hasLoginForm) {
                window.webkit.messageHandlers.loginCapture.postMessage({
                    type: 'formDetected',
                    host: window.location.host
                });
            }
        }

        // Run setup when DOM is ready
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', setup);
        } else {
            setup();
        }

        // Watch for dynamically added forms
        const observer = new MutationObserver(function(mutations) {
            let shouldRecheck = false;
            mutations.forEach(m => {
                if (m.addedNodes.length) shouldRecheck = true;
            });
            if (shouldRecheck) {
                setup();
            }
        });

        observer.observe(document.body || document.documentElement, {
            childList: true,
            subtree: true
        });
    })();
    """

    /// Script to autofill credentials
    static func autofill(username: String, password: String) -> String {
        let escapedUsername = username.replacingOccurrences(of: "'", with: "\\'")
        let escapedPassword = password.replacingOccurrences(of: "'", with: "\\'")

        return """
        (function() {
            const passwordFields = document.querySelectorAll('input[type="password"]');

            passwordFields.forEach(pf => {
                // Find username field
                const form = pf.closest('form');
                let usernameField = null;

                if (form) {
                    const inputs = form.querySelectorAll('input[type="text"], input[type="email"], input:not([type])');
                    for (const input of inputs) {
                        if (input.type !== 'hidden' && input.type !== 'submit') {
                            if (input.compareDocumentPosition(pf) & Node.DOCUMENT_POSITION_FOLLOWING) {
                                usernameField = input;
                            }
                        }
                    }
                    if (!usernameField && inputs.length > 0) {
                        usernameField = inputs[0];
                    }
                }

                // Fill in values
                if (usernameField) {
                    usernameField.value = '\(escapedUsername)';
                    usernameField.dispatchEvent(new Event('input', { bubbles: true }));
                    usernameField.dispatchEvent(new Event('change', { bubbles: true }));
                }

                pf.value = '\(escapedPassword)';
                pf.dispatchEvent(new Event('input', { bubbles: true }));
                pf.dispatchEvent(new Event('change', { bubbles: true }));
            });

            return passwordFields.length > 0;
        })();
        """
    }

    /// Script to check if page has login forms
    static let hasLoginForm = """
    (function() {
        return document.querySelectorAll('input[type="password"]').length > 0;
    })();
    """
}
