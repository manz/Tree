//
//  AppConstants.swift
//  Tree
//
//  Central location for app-wide constants
//

import Foundation

enum AppConstants {
    // MARK: - Default URLs
    // Force-unwrap is safe here - these are compile-time constants with known-valid URLs
    static let defaultURL = URL(string: "https://www.apple.com")!
    static let searchBaseURL = "https://www.google.com/search?q="

    // MARK: - Helper Methods
    /// Creates a search URL from a query, returning defaultURL if encoding fails
    static func searchURL(for query: String) -> URL {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(searchBaseURL)\(encoded)") else {
            return defaultURL
        }
        return url
    }
}
