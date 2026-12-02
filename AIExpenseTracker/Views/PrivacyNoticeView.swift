//
//  PrivacyNoticeView.swift
//  AIExpenseTracker
//

import SwiftUI

struct PrivacyNoticeView: View {
    var body: some View {
        List {
            Section("Stays on this iPhone") {
                row("internaldrive", "Your history",
                    "Saved expenses, receipt thumbnails and line items are stored in this app's database on your device. There is no account and no cloud sync.")
                row("lock.shield", "Optional lock",
                    "You can lock History and Dashboard with Face ID, Touch ID or your passcode in Settings.")
            }

            Section("Sent to AI to read a receipt") {
                row("text.viewfinder", "Masked text only",
                    "Text is read on your device first. Phone numbers, e-mails, card numbers, Aadhaar, PAN and UPI IDs are replaced with placeholders like [PHONE] before anything is sent.")
                row("arrow.triangle.branch", "Where it goes",
                    "The masked text goes to a small server we run (Cloudflare), which forwards it to Google Gemini and returns the result. The server does not store or log receipt contents.")
            }

            Section("Please know") {
                row("exclamationmark.triangle", "Not everything is masked",
                    "Names, addresses, merchant names, items and amounts are not masked because the AI needs them. Don't scan receipts you would not want processed by a third-party AI service.")
                row("photo", "Photos are off by default",
                    "If the text can't be read, the app asks before sending the photo. Photos can't be masked. You can allow this once, always, or never in Settings.")
                row("externaldrive.badge.icloud", "Backups",
                    "Your history may be included in your normal device backups.")
                row("trash", "You are in control",
                    "Settings > Delete All History removes everything saved by this app.")
            }
        }
        .navigationTitle("Privacy Notice")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(.indigo)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
