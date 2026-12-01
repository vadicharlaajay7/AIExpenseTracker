//
//  AppConfig.swift
//  AIExpenseTracker
//
//  The Worker URL is NOT a secret (anyone can see it in network traffic). The Gemini API key
//  lives only in Cloudflare, so there is nothing sensitive to extract from the app binary.
//

import Foundation

enum AppConfig {
    /// Your deployed Worker URL with no trailing slash, e.g. https://expense-gemini-proxy.yourname.workers.dev
    static let proxyBaseURL = URL(string: "https://expense-gemini-proxy.ajay-expense.workers.dev")!
    
    static var isConfigured: Bool {
        !proxyBaseURL.absoluteString.contains("YOUR-SUBDOMAIN")
    }
}
