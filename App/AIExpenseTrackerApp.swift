//
//  AIExpenseTrackerApp.swift
//  AIExpenseTracker
//

import SwiftUI
import SwiftData

@main
struct AIExpenseTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: SavedExpense.self)
    }
}
