//
//  RootView.swift
//  AIExpenseTracker
//

import SwiftUI

struct RootView: View {
    @StateObject private var lock = AppLockManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            ContentView()
                .tabItem { Label("Scan", systemImage: "doc.text.viewfinder") }
            LockGate { HistoryView() }
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
            LockGate { DashboardView() }
                .tabItem { Label("Dashboard", systemImage: "chart.pie.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .environmentObject(lock)
        .overlay {
            if lock.isEnabled && scenePhase != .active { PrivacyCover() }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background { lock.lockIfNeeded() }
        }
    }
}
