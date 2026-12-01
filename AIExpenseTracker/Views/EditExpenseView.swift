//
//  EditExpenseView.swift
//  AIExpenseTracker
//
//  Used both to review a fresh scan and to edit a saved expense.
//

import SwiftUI

struct EditExpenseView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ExpenseDraft
    private let title: String
    private let onSave: (ExpenseDraft) -> Void

    init(draft: ExpenseDraft, title: String = "Edit Expense", onSave: @escaping (ExpenseDraft) -> Void) {
        _draft = State(initialValue: draft)
        self.title = title
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Merchant") {
                    TextField("Merchant name", text: $draft.merchantName)
                }

                Section("Amounts") {
                    HStack {
                        Text("Total")
                        Spacer()
                        TextField("0.00", text: $draft.totalText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Tax")
                        Spacer()
                        TextField("0.00", text: $draft.taxText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Currency")
                        Spacer()
                        TextField("INR", text: $draft.currency)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }

                Section("Details") {
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                    Picker("Category", selection: $draft.category) {
                        ForEach(ExpenseCategory.allCases, id: \.self) { category in
                            Label(category.rawValue, systemImage: category.icon).tag(category)
                        }
                    }
                    Toggle("Recurring subscription", isOn: $draft.isSubscription)
                }

                if let error = draft.validationError {
                    Section {
                        Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.validationError != nil)
                }
            }
        }
    }
}
