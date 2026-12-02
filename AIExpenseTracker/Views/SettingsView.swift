//
//  SettingsView.swift
//  AIExpenseTracker
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    @EnvironmentObject private var lock: AppLockManager
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AIPrivacySettings.allowPhotoUploadKey) private var allowPhotoUpload = false
    @State private var showDeleteConfirm = false

    private var lockBinding: Binding<Bool> {
        Binding(get: { lock.isEnabled },
                set: { newValue in Task { await lock.setEnabled(newValue) } })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Lock History & Dashboard", isOn: lockBinding)
                } header: {
                    Text("Security")
                } footer: {
                    if let message = lock.errorMessage {
                        Text(message).foregroundStyle(.orange)
                    } else {
                        Text("Uses Face ID, Touch ID or your device passcode. The Scan tab stays open.")
                    }
                }

                Section {
                    Toggle("Always allow photo upload", isOn: $allowPhotoUpload)
                    NavigationLink("Privacy Notice") { PrivacyNoticeView() }
                } header: {
                    Text("AI & Privacy")
                } footer: {
                    Text("Receipt text is masked on your device before it is sent. Photos cannot be masked, so photo upload is off unless you allow it.")
                }

                Section {
                    Button("Delete All History", role: .destructive) { showDeleteConfirm = true }
                } footer: {
                    Text("Removes every saved expense from this device. It can't be undone.")
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Delete all saved expenses?",
                                isPresented: $showDeleteConfirm,
                                titleVisibility: .visible) {
                Button("Delete All", role: .destructive) {
                    Task {
                        if await lock.reauthenticate(reason: "Delete all history") { deleteAll() }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func deleteAll() {
        try? modelContext.delete(model: SavedExpense.self)
        try? modelContext.save()
    }
}
