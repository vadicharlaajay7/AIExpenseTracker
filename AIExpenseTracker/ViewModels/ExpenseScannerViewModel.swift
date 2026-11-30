//
//  ExpenseScannerViewModel.swift
//  AIExpenseTracker
//

import SwiftUI
import PhotosUI
import Combine
@MainActor
final class ExpenseScannerViewModel: ObservableObject {
    @Published var selectedImage: UIImage?
    @Published var scannedExpense: ExpenseReceipt?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isReviewed = false
    @Published var stage: ScanStage = .idle
    @Published var scanDuration: TimeInterval?

    // The property the PhotosPicker binds to in ContentView
    @Published var imageSelection: PhotosPickerItem? = nil {
        didSet {
            guard let imageSelection else { return }
            loadTransferable(from: imageSelection)
        }
    }

    private let service: ExpenseExtracting
    private var scanTask: Task<Void, Never>?

    init(service: ExpenseExtracting = AIExpenseService()) {
        self.service = service
    }

    /// Cancels any scan in flight so two quick picks cannot race each other.
    private func loadTransferable(from item: PhotosPickerItem) {
        scanTask?.cancel()
        scanTask = Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let uiImage = UIImage(data: data) else {
                    errorMessage = "Could not read the selected image."
                    return
                }
                await analyzeReceipt(image: uiImage)
            } catch {
                if !Task.isCancelled { errorMessage = "Failed to load the selected image." }
            }
        }
    }

    func analyzeReceipt(image: UIImage) async {
        selectedImage = image
        isLoading = true
        errorMessage = nil
        scannedExpense = nil
        isReviewed = false
        scanDuration = nil
        stage = .reading
        let started = Date()

        do {
            let receipt = try await service.extractExpense(from: image) { [weak self] newStage in
                Task { @MainActor in self?.stage = newStage }
            }
            guard !Task.isCancelled else { return }   // a newer scan owns the UI now
            scannedExpense = receipt
            scanDuration = Date().timeIntervalSince(started)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }

        stage = .idle
        isLoading = false
    }

    /// Re-runs the scan on the image already on screen.
    func retry() {
        guard let image = selectedImage else { return }
        scanTask?.cancel()
        scanTask = Task { await analyzeReceipt(image: image) }
    }

    func markReviewed() {
        isReviewed = true
    }

    func reset() {
        scanTask?.cancel()
        selectedImage = nil
        scannedExpense = nil
        errorMessage = nil
        isLoading = false
        isReviewed = false
        scanDuration = nil
        stage = .idle
        imageSelection = nil
    }
}
