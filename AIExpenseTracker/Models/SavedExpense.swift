//
//  SavedExpense.swift
//  AIExpenseTracker
//

import Foundation
import SwiftData

@Model
final class SavedExpense {
    var merchantName: String
    var date: Date
    var totalAmount: Decimal
    var taxAmount: Decimal
    var currency: String
    var categoryRaw: String
    var isSubscription: Bool
    var createdAt: Date
    @Attribute(.externalStorage) var thumbnailData: Data?
    var itemsData: Data?          // line items as JSON (optional property = automatic lightweight migration)

    init(merchantName: String,
         date: Date,
         totalAmount: Decimal,
         taxAmount: Decimal,
         currency: String,
         category: ExpenseCategory,
         isSubscription: Bool,
         thumbnailData: Data? = nil,
         createdAt: Date = .now) {
        self.merchantName = merchantName
        self.date = date
        self.totalAmount = totalAmount
        self.taxAmount = taxAmount
        self.currency = currency
        self.categoryRaw = category.rawValue
        self.isSubscription = isSubscription
        self.thumbnailData = thumbnailData
        self.createdAt = createdAt
    }

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var items: [LineItem] {
        get {
            guard let itemsData else { return [] }
            return (try? JSONDecoder().decode([LineItem].self, from: itemsData)) ?? []
        }
        set {
            itemsData = newValue.isEmpty ? nil : (try? JSONEncoder().encode(newValue))
        }
    }

    var formattedTotal: String { totalAmount.formatted(.currency(code: currency)) }

    /// Returns nil if the draft is invalid, so bad data can never reach the store.
    static func make(from draft: ExpenseDraft, thumbnailData: Data?) -> SavedExpense? {
        guard draft.validationError == nil, let total = draft.total, let tax = draft.tax else { return nil }
        let expense = SavedExpense(merchantName: draft.merchantName.trimmingCharacters(in: .whitespacesAndNewlines),
                                   date: draft.date,
                                   totalAmount: total,
                                   taxAmount: tax,
                                   currency: draft.currencyCode,
                                   category: draft.category,
                                   isSubscription: draft.isSubscription,
                                   thumbnailData: thumbnailData)
        expense.items = LineItem.cleaned(draft.items)
        return expense
    }

    /// Applies an edited draft. Returns false (and changes nothing) if the draft is invalid.
    @discardableResult
    func apply(_ draft: ExpenseDraft) -> Bool {
        guard draft.validationError == nil, let total = draft.total, let tax = draft.tax else { return false }
        merchantName = draft.merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        date = draft.date
        totalAmount = total
        taxAmount = tax
        currency = draft.currencyCode
        category = draft.category
        isSubscription = draft.isSubscription
        items = LineItem.cleaned(draft.items)
        return true
    }
}
