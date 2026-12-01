//
//  ExpenseAnalytics.swift
//  AIExpenseTracker
//
//  Pure functions over plain value types, so every chart number is unit-testable
//  without SwiftData or SwiftUI.
//

import Foundation

/// Plain-value copy of a SavedExpense.
struct ExpenseSnapshot: Equatable {
    let merchantName: String
    let date: Date
    let total: Decimal
    let tax: Decimal
    let currency: String
    let category: ExpenseCategory
    let isSubscription: Bool
}

extension SavedExpense {
    var snapshot: ExpenseSnapshot {
        ExpenseSnapshot(merchantName: merchantName,
                        date: date,
                        total: totalAmount,
                        tax: taxAmount,
                        currency: currency,
                        category: category,
                        isSubscription: isSubscription)
    }
}

enum ExpenseAnalytics {

    // MARK: - Result types
    struct CategoryTotal: Identifiable, Equatable {
        let category: ExpenseCategory
        let total: Decimal
        var id: ExpenseCategory { category }
        var doubleTotal: Double { NSDecimalNumber(decimal: total).doubleValue }
    }

    struct MonthTotal: Identifiable, Equatable {
        let month: Date                      // first day of the month
        let total: Decimal
        var id: Date { month }
        var doubleTotal: Double { NSDecimalNumber(decimal: total).doubleValue }
    }

    struct RecurringCharge: Identifiable, Equatable {
        let id: String                       // normalized merchant name
        let merchant: String
        let latestAmount: Decimal
        let chargeCount: Int
        let lastDate: Date
    }

    enum Period: String, CaseIterable, Identifiable {
        case thisMonth = "This Month"
        case last3Months = "3 Months"
        case last12Months = "12 Months"
        case all = "All Time"

        var id: String { rawValue }

        func startDate(now: Date = Date(), calendar: Calendar = .current) -> Date? {
            guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) else { return nil }
            switch self {
            case .thisMonth:    return monthStart
            case .last3Months:  return calendar.date(byAdding: .month, value: -2, to: monthStart)
            case .last12Months: return calendar.date(byAdding: .month, value: -11, to: monthStart)
            case .all:          return nil
            }
        }
    }

    // MARK: - Currencies
    /// Most-used currency first. Amounts in different currencies are never added together.
    static func currencies(in items: [ExpenseSnapshot]) -> [String] {
        let counts = Dictionary(grouping: items, by: \.currency).mapValues(\.count)
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map(\.key)
    }

    // MARK: - Filtering
    static func filter(_ items: [ExpenseSnapshot],
                       currency: String,
                       period: Period,
                       now: Date = Date(),
                       calendar: Calendar = .current) -> [ExpenseSnapshot] {
        let start = period.startDate(now: now, calendar: calendar)
        return items.filter { item in
            item.currency == currency && (start == nil || item.date >= start!)
        }
    }

    // MARK: - Category breakdown
    static func categoryTotals(_ items: [ExpenseSnapshot], currency: String) -> [CategoryTotal] {
        let grouped = Dictionary(grouping: items.filter { $0.currency == currency }, by: \.category)
        return grouped
            .map { CategoryTotal(category: $0.key, total: $0.value.reduce(Decimal.zero) { $0 + $1.total }) }
            .sorted { $0.total != $1.total ? $0.total > $1.total : $0.category.rawValue < $1.category.rawValue }
    }

    // MARK: - Monthly trend
    /// Oldest to newest, always `months` entries (empty months are 0 so the chart has no gaps).
    static func monthlyTotals(_ items: [ExpenseSnapshot],
                              currency: String,
                              months: Int = 6,
                              now: Date = Date(),
                              calendar: Calendar = .current) -> [MonthTotal] {
        guard months > 0,
              let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) else { return [] }

        let starts = (0..<months).compactMap {
            calendar.date(byAdding: .month, value: -(months - 1 - $0), to: thisMonth)
        }

        var totals: [Date: Decimal] = [:]
        for item in items where item.currency == currency {
            guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: item.date)) else { continue }
            totals[start, default: 0] += item.total
        }
        return starts.map { MonthTotal(month: $0, total: totals[$0] ?? 0) }
    }

    // MARK: - Recurring charges
    /// Groups expenses flagged as subscriptions by merchant (case-insensitive).
    /// The newest charge is treated as the current price.
    static func recurringCharges(_ items: [ExpenseSnapshot], currency: String) -> [RecurringCharge] {
        let subscriptions = items.filter { $0.isSubscription && $0.currency == currency }
        let grouped = Dictionary(grouping: subscriptions) {
            $0.merchantName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return grouped
            .compactMap { key, group -> RecurringCharge? in
                guard let latest = group.max(by: { $0.date < $1.date }) else { return nil }
                return RecurringCharge(id: key,
                                       merchant: latest.merchantName,
                                       latestAmount: latest.total,
                                       chargeCount: group.count,
                                       lastDate: latest.date)
            }
            .sorted { $0.latestAmount != $1.latestAmount ? $0.latestAmount > $1.latestAmount : $0.merchant < $1.merchant }
    }

    /// Assumes every recurring charge repeats monthly (no frequency detection yet).
    static func estimatedMonthlyTotal(_ charges: [RecurringCharge]) -> Decimal {
        charges.reduce(Decimal.zero) { $0 + $1.latestAmount }
    }
}
