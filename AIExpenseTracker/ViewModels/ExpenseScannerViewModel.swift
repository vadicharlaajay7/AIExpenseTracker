//
//  ExpenseScannerViewModel.swift
//  AIExpenseTracker
//

import SwiftUI
import PhotosUI
import SwiftData
import Combine
enum ThumbnailMaker {
    /// Small JPEG for the history list (keeps the database light).
    static func jpegData(from image: UIImage, maxDimension: CGFloat = 240) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.6)
    }
}

enum SaveOutcome: Equatable {
    case saved
    case duplicateFound([DuplicateMatch])
}

@MainActor
final class ExpenseScannerViewModel: ObservableObject {
    @Published var selectedImage: UIImage?
    @Published var scannedExpense: ExpenseReceipt?
    @Published var draft: ExpenseDraft?              // editable copy of scannedExpense
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isReviewed = false                // true once saved to history
    @Published var stage: ScanStage = .idle
    @Published var scanDuration: TimeInterval?
    @Published private(set) var duplicateMatches: [DuplicateMatch] = []
    @Published var needsPhotoConsent = false         // text could not be read; photo upload needs the user's OK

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
        draft = nil
        isReviewed = false
        scanDuration = nil
        needsPhotoConsent = false
        duplicateMatches = []
        stage = .reading
        let started = Date()

        do {
            let receipt = try await service.extractExpense(from: image) { [weak self] newStage in
                Task { @MainActor in self?.stage = newStage }
            }
            guard !Task.isCancelled else { return }   // a newer scan owns the UI now
            scannedExpense = receipt
            draft = ExpenseDraft(receipt: receipt)
            scanDuration = Date().timeIntervalSince(started)
        } catch {
            guard !Task.isCancelled else { return }
            if case ExpenseServiceError.needsPhotoConsent = error { needsPhotoConsent = true }
            errorMessage = error.localizedDescription
        }

        stage = .idle
        isLoading = false
    }

    /// Starts a scan for an image from the camera (cancels any scan already running).
    func startScan(image: UIImage) {
        scanTask?.cancel()
        scanTask = Task { await analyzeReceipt(image: image) }
    }

    /// User agreed to send the unmasked photo this one time.
    func retryWithPhotoUpload() {
        AIPrivacySettings.allowPhotoUploadOnce()
        retry()
    }

    /// Re-runs the scan on the image already on screen.
    func retry() {
        guard let image = selectedImage else { return }
        scanTask?.cancel()
        scanTask = Task { await analyzeReceipt(image: image) }
    }

    // MARK: - Editing & saving
    /// Replaces the draft with the user's edits. Ignored once the receipt is saved.
    func updateDraft(_ newDraft: ExpenseDraft) {
        guard !isReviewed else { return }
        draft = newDraft
    }

    /// Saves the current draft to SwiftData.
    /// - Throws if the draft is invalid. Saving twice is a no-op.
    /// - Returns `.duplicateFound` (and saves nothing) when History already holds a matching receipt,
    ///   unless `allowDuplicate` is true. The UI then asks the user what to do.
    @discardableResult
    func save(in context: ModelContext, allowDuplicate: Bool = false) throws -> SaveOutcome {
        guard let draft, !isReviewed else { return .saved }
        if let error = draft.validationError { throw error }

        if !allowDuplicate {
            let existing = try context.fetch(FetchDescriptor<SavedExpense>()).map(\.snapshot)
            let matches = DuplicateDetector.findDuplicates(of: draft, in: existing)
            if !matches.isEmpty {
                duplicateMatches = matches
                return .duplicateFound(matches)
            }
        }

        let thumbnail = selectedImage.flatMap { ThumbnailMaker.jpegData(from: $0) }
        guard let expense = SavedExpense.make(from: draft, thumbnailData: thumbnail) else {
            throw ExpenseDraft.ValidationError.invalidTotal
        }
        context.insert(expense)
        try context.save()
        duplicateMatches = []
        isReviewed = true
        return .saved
    }

    func reset() {
        scanTask?.cancel()
        selectedImage = nil
        scannedExpense = nil
        draft = nil
        errorMessage = nil
        isLoading = false
        isReviewed = false
        scanDuration = nil
        needsPhotoConsent = false
        duplicateMatches = []
        stage = .idle
        imageSelection = nil
    }
}
