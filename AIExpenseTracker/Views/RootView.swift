//
//  RootView.swift
//  AIExpenseTracker
//

import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            ContentView()
                .tabItem { Label("Scan", systemImage: "doc.text.viewfinder") }
            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "chart.pie.fill") }
        }
    }
}
