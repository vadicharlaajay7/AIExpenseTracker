//
//  ExpenseReceipt.swift
//  AIExpenseTracker
//

import Foundation

enum ExpenseCategory: String, Codable, CaseIterable {
    case food = "Food"
    case travel = "Travel"
    case shopping = "Shopping"
    case utilities = "Utilities"
    case entertainment = "Entertainment"
    case health = "Health"
    case other = "Other"

    /// Unknown strings from the model fall back to .other instead of failing the whole decode.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ExpenseCategory(rawValue: raw) ?? .other
    }
}

struct ExpenseReceipt: Codable, Equatable {
    let merchantName: String
    let date: String            // "YYYY-MM-DD" as returned by the model; use parsedDate for a Date
    let totalAmount: Decimal
    let taxAmount: Decimal
    let currency: String        // ISO 4217, e.g. "INR", "USD"
    let category: ExpenseCategory
    let isSubscription: Bool
    var items: [LineItem]? = nil   // optional: older responses and tests have no items

    // MARK: - UI Helpers
    var parsedDate: Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: date)
    }

    /// Falls back to INR if the model returns something that is not a 3-letter code.
    var currencyCode: String {
        let code = currency.trimmingCharacters(in: .whitespaces).uppercased()
        return code.count == 3 ? code : "INR"
    }

    var formattedTotal: String { totalAmount.formatted(.currency(code: currencyCode)) }
    var formattedTax: String { taxAmount.formatted(.currency(code: currencyCode)) }
}
