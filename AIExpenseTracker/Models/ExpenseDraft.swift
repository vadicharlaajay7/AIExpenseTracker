//
//  ExpenseDraft.swift
//  AIExpenseTracker
//
//  The editable, validated copy of a scanned receipt. Pure value type, so it is easy to unit test.
//

import Foundation

struct ExpenseDraft: Equatable {
    var merchantName: String
    var date: Date
    var totalText: String
    var taxText: String
    var currency: String
    var category: ExpenseCategory
    var isSubscription: Bool
    var items: [LineItem] = []

    enum ValidationError: LocalizedError, Equatable {
        case emptyMerchant, invalidTotal, invalidTax, taxExceedsTotal, invalidCurrency

        var errorDescription: String? {
            switch self {
            case .emptyMerchant:   return "Merchant name can't be empty."
            case .invalidTotal:    return "Enter a total greater than 0."
            case .invalidTax:      return "Tax must be a valid number."
            case .taxExceedsTotal: return "Tax can't be higher than the total."
            case .invalidCurrency: return "Currency must be a 3-letter code like INR or USD."
            }
        }
    }

    // MARK: - Parsing
    /// Accepts "1,234.50", "₹560", "$12". Rejects "12abc", "", "-5" (Decimal(string:) alone is too lenient).
    static func parseAmount(_ text: String) -> Decimal? {
        let cleaned = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "₹", with: "")
            .replacingOccurrences(of: "$", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard cleaned.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }

    var total: Decimal? { Self.parseAmount(totalText) }

    /// Empty tax means "no tax shown" and counts as 0.
    var tax: Decimal? {
        taxText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Self.parseAmount(taxText)
    }

    var currencyCode: String { currency.trimmingCharacters(in: .whitespaces).uppercased() }

    var validationError: ValidationError? {
        if merchantName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .emptyMerchant }
        guard let total, total > 0 else { return .invalidTotal }
        guard let tax else { return .invalidTax }
        if tax > total { return .taxExceedsTotal }
        if currencyCode.count != 3 || !currencyCode.allSatisfy(\.isLetter) { return .invalidCurrency }
        return nil
    }

    var formattedTotal: String { total?.formatted(.currency(code: currencyCode)) ?? totalText }
}

// MARK: - Conversions
extension ExpenseDraft {
    init(receipt: ExpenseReceipt) {
        self.init(merchantName: receipt.merchantName,
                  date: receipt.parsedDate ?? Date(),
                  totalText: String(describing: receipt.totalAmount),
                  taxText: String(describing: receipt.taxAmount),
                  currency: receipt.currencyCode,
                  category: receipt.category,
                  isSubscription: receipt.isSubscription,
                  items: LineItem.cleaned(receipt.items ?? []))
    }

    init(saved: SavedExpense) {
        self.init(merchantName: saved.merchantName,
                  date: saved.date,
                  totalText: String(describing: saved.totalAmount),
                  taxText: String(describing: saved.taxAmount),
                  currency: saved.currency,
                  category: saved.category,
                  isSubscription: saved.isSubscription,
                  items: saved.items)
    }
}
