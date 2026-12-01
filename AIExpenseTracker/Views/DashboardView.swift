//
//  DashboardView.swift
//  AIExpenseTracker
//

import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    @Query(sort: \SavedExpense.date, order: .reverse) private var expenses: [SavedExpense]

    @State private var period: ExpenseAnalytics.Period = .thisMonth
    @State private var selectedCurrency: String?

    // MARK: - Derived data (all numbers come from the tested ExpenseAnalytics functions)
    private var snapshots: [ExpenseSnapshot] { expenses.map(\.snapshot) }
    private var currencies: [String] { ExpenseAnalytics.currencies(in: snapshots) }

    private var currency: String {
        if let selectedCurrency, currencies.contains(selectedCurrency) { return selectedCurrency }
        return currencies.first ?? "INR"
    }

    private var periodItems: [ExpenseSnapshot] {
        ExpenseAnalytics.filter(snapshots, currency: currency, period: period)
    }
    private var periodTotal: Decimal { periodItems.reduce(Decimal.zero) { $0 + $1.total } }
    private var periodTax: Decimal { periodItems.reduce(Decimal.zero) { $0 + $1.tax } }
    private var categoryTotals: [ExpenseAnalytics.CategoryTotal] {
        ExpenseAnalytics.categoryTotals(periodItems, currency: currency)
    }
    private var monthly: [ExpenseAnalytics.MonthTotal] {
        ExpenseAnalytics.monthlyTotals(snapshots, currency: currency)
    }
    private var recurring: [ExpenseAnalytics.RecurringCharge] {
        ExpenseAnalytics.recurringCharges(snapshots, currency: currency)
    }

    private func money(_ value: Decimal) -> String { value.formatted(.currency(code: currency)) }

    // MARK: - Body
    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView("Nothing to chart yet",
                                           systemImage: "chart.pie",
                                           description: Text("Save a few receipts and your spending will show up here."))
                } else {
                    ScrollView {
                        VStack(spacing: 20) {
                            Picker("Period", selection: $period) {
                                ForEach(ExpenseAnalytics.Period.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)

                            summaryCard
                            categoryCard
                            monthlyCard
                            recurringCard

                            if currencies.count > 1 {
                                Text("Showing \(currency) only. Other currencies are not converted.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    }
                    .background(Color(.systemGroupedBackground).ignoresSafeArea())
                }
            }
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if currencies.count > 1 { currencyMenu }
                }
            }
        }
    }

    private var currencyMenu: some View {
        Menu {
            Picker("Currency", selection: Binding(get: { currency }, set: { selectedCurrency = $0 })) {
                ForEach(currencies, id: \.self) { Text($0).tag($0) }
            }
        } label: {
            Label(currency, systemImage: "coloncurrencysign.circle")
        }
    }

    // MARK: - Cards
    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Total spent · \(period.rawValue)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(money(periodTotal))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            HStack(spacing: 16) {
                stat("Receipts", "\(periodItems.count)")
                if !periodItems.isEmpty {
                    stat("Average", money(periodTotal / Decimal(periodItems.count)))
                    stat("Tax", money(periodTax))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
    }

    private var categoryCard: some View {
        card("By category") {
            if categoryTotals.isEmpty {
                emptyNote("No spending in this period.")
            } else {
                Chart(categoryTotals) { item in
                    SectorMark(angle: .value("Spent", item.doubleTotal),
                               innerRadius: .ratio(0.62),
                               angularInset: 1.5)
                        .cornerRadius(4)
                        .foregroundStyle(item.category.color)
                }
                .frame(height: 220)

                VStack(spacing: 10) {
                    ForEach(categoryTotals) { item in
                        HStack(spacing: 10) {
                            Circle().fill(item.category.color).frame(width: 10, height: 10)
                            Text(item.category.rawValue)
                            Spacer()
                            Text(money(item.total)).fontWeight(.medium)
                            Text(share(of: item.total).formatted(.percent.precision(.fractionLength(0))))
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private func share(of value: Decimal) -> Double {
        guard periodTotal > 0 else { return 0 }
        return NSDecimalNumber(decimal: value / periodTotal).doubleValue
    }

    private var monthlyCard: some View {
        card("Last 6 months") {
            Chart(monthly) { item in
                BarMark(x: .value("Month", item.month, unit: .month),
                        y: .value("Spent", item.doubleTotal))
                    .foregroundStyle(Color.indigo.gradient)
                    .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
            .frame(height: 180)
        }
    }

    private var recurringCard: some View {
        card("Recurring charges") {
            if recurring.isEmpty {
                emptyNote("Turn on \"Recurring subscription\" when editing an expense to track it here.")
            } else {
                HStack {
                    Text("Estimated per month")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("≈ " + money(ExpenseAnalytics.estimatedMonthlyTotal(recurring)))
                        .font(.headline)
                }
                .font(.subheadline)

                VStack(spacing: 12) {
                    ForEach(recurring) { charge in
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .foregroundStyle(.indigo)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(charge.merchant).font(.subheadline.weight(.semibold))
                                Text("\(charge.chargeCount) charge\(charge.chargeCount == 1 ? "" : "s") · last \(charge.lastDate.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(charge.latestAmount)).font(.subheadline.weight(.bold))
                        }
                    }
                }

                Text("Assumes each charge repeats monthly.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Helpers
    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
