//
//  HistoryView.swift
//  AIExpenseTracker
//

import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedExpense.date, order: .reverse) private var expenses: [SavedExpense]

    @State private var searchText = ""
    @State private var selectedCategory: ExpenseCategory?
    @State private var editing: SavedExpense?

    private struct MonthSection: Identifiable {
        let id: Date                       // first day of the month
        let items: [SavedExpense]
    }

    private var filtered: [SavedExpense] {
        expenses.filter { expense in
            (selectedCategory == nil || expense.category == selectedCategory)
            && (searchText.isEmpty || expense.merchantName.localizedCaseInsensitiveContains(searchText))
        }
    }

    private var sections: [MonthSection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filtered) { expense in
            calendar.date(from: calendar.dateComponents([.year, .month], from: expense.date)) ?? expense.date
        }
        return grouped
            .map { MonthSection(id: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.id > $1.id }
    }

    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView("No expenses yet",
                                           systemImage: "tray",
                                           description: Text("Scan a receipt and tap Save to History."))
                } else if filtered.isEmpty {
                    ContentUnavailableView("No matches",
                                           systemImage: "magnifyingglass",
                                           description: Text("Try a different search or category."))
                } else {
                    list
                }
            }
            .navigationTitle("History")
            .searchable(text: $searchText, prompt: "Search merchants")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !filtered.isEmpty { exportLink }
                    filterMenu
                }
            }
            .sheet(item: $editing) { expense in
                EditExpenseView(draft: ExpenseDraft(saved: expense), title: "Edit Expense") { newDraft in
                    if expense.apply(newDraft) { try? modelContext.save() }
                }
            }
        }
    }

    // MARK: - List
    private var possibleDuplicateIDs: Set<PersistentIdentifier> {
        let flagged = DuplicateDetector.duplicateIndices(in: expenses.map(\.snapshot))
        return Set(flagged.map { expenses[$0].persistentModelID })
    }

    private var list: some View {
        let duplicateIDs = possibleDuplicateIDs
        return List {
            Section {
                HStack {
                    Text(selectedCategory == nil ? "All expenses" : selectedCategory!.rawValue)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(totalText(for: filtered))
                        .font(.title3.weight(.bold))
                }
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { expense in
                        Button { editing = expense } label: { row(expense, isDuplicate: duplicateIDs.contains(expense.persistentModelID)) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { offsets in delete(offsets, in: section.items) }
                } header: {
                    HStack {
                        Text(section.id.formatted(.dateTime.month(.wide).year()))
                        Spacer()
                        Text(totalText(for: section.items))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func row(_ expense: SavedExpense, isDuplicate: Bool) -> some View {
        HStack(spacing: 12) {
            thumbnail(for: expense)

            VStack(alignment: .leading, spacing: 4) {
                Text(expense.merchantName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Image(systemName: expense.category.icon)
                        .foregroundStyle(expense.category.color)
                    Text(expense.date.formatted(date: .abbreviated, time: .omitted))
                    if expense.isSubscription {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if isDuplicate {
                    Label("Possible duplicate", systemImage: "doc.on.doc.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            Text(expense.formattedTotal)
                .font(.subheadline.weight(.bold))
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func thumbnail(for expense: SavedExpense) -> some View {
        if let data = expense.thumbnailData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(expense.category.color.opacity(0.18))
                .frame(width: 44, height: 44)
                .overlay(Image(systemName: expense.category.icon).foregroundStyle(expense.category.color))
        }
    }

    // MARK: - Filter menu
    private var filterMenu: some View {
        Menu {
            Picker("Category", selection: $selectedCategory) {
                Text("All").tag(ExpenseCategory?.none)
                ForEach(ExpenseCategory.allCases, id: \.self) { category in
                    Label(category.rawValue, systemImage: category.icon).tag(ExpenseCategory?.some(category))
                }
            }
        } label: {
            Image(systemName: selectedCategory == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
    }

    // MARK: - CSV export (exports exactly what the current search and filter show)
    private var exportFilename: String {
        "expenses-\(Date().formatted(.iso8601.year().month().day())).csv"
    }

    private var exportLink: some View {
        ShareLink(item: CSVDocument(text: CSVExporter.csv(from: filtered.map(\.snapshot)),
                                    filename: exportFilename),
                  preview: SharePreview(exportFilename, image: Image(systemName: "tablecells")))
    }

    // MARK: - Helpers
    /// Only adds amounts that share a currency; never sums ₹ with $.
    private func totalText(for items: [SavedExpense]) -> String {
        let currencies = Set(items.map(\.currency))
        guard currencies.count == 1, let code = currencies.first else {
            return "\(items.count) receipts · mixed currencies"
        }
        let sum = items.reduce(Decimal.zero) { $0 + $1.totalAmount }
        return sum.formatted(.currency(code: code))
    }

    private func delete(_ offsets: IndexSet, in items: [SavedExpense]) {
        for index in offsets { modelContext.delete(items[index]) }
        try? modelContext.save()
    }
}
