//
//  LineItem.swift
//  AIExpenseTracker
//

import Foundation

struct LineItem: Codable, Equatable {
    var name: String
    var quantity: Decimal
    var price: Decimal          // total for this line (quantity x unit price)

    /// Drops blank names, non-positive quantities and negative prices; caps the list at 60 entries.
    static func cleaned(_ items: [LineItem]) -> [LineItem] {
        let valid = items.filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.quantity > 0 && $0.price >= 0
        }
        return Array(valid.prefix(60))
    }
}
