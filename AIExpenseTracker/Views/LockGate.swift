//
//  LockGate.swift
//  AIExpenseTracker
//

import SwiftUI

/// Shows its content only while the app is unlocked.
struct LockGate<Content: View>: View {
    @EnvironmentObject private var lock: AppLockManager
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        if lock.isLocked {
            LockedView()
        } else {
            content()
        }
    }
}

struct LockedView: View {
    @EnvironmentObject private var lock: AppLockManager

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Locked")
                .font(.title2.bold())
            Text("Unlock to see your expenses.")
                .foregroundStyle(.secondary)
            Button {
                Task { await lock.unlock() }
            } label: {
                Label("Unlock", systemImage: "faceid")
                    .font(.headline)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .background(Color.indigo)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .task { await lock.unlock() }          // prompt automatically when the locked screen appears
    }
}

/// Covers the app in the task switcher so receipts never show in the app snapshot.
struct PrivacyCover: View {
    var body: some View {
        Rectangle()
            .fill(.regularMaterial)
            .ignoresSafeArea()
            .overlay(
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
            )
    }
}
