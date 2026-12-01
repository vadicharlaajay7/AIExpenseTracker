import XCTest
import SwiftData
import UIKit
@testable import AIExpenseTracker

@MainActor
final class ExpenseStoreTests: XCTestCase {

    private final class MockService: ExpenseExtracting {
        let result: Result<ExpenseReceipt, Error>
        init(_ result: Result<ExpenseReceipt, Error>) { self.result = result }

        func extractExpense(from image: UIImage,
                            onStage: @escaping @Sendable (ScanStage) -> Void) async throws -> ExpenseReceipt {
            try result.get()
        }
    }

    private var container: ModelContainer!
    private var context: ModelContext!

    private let sample = ExpenseReceipt(merchantName: "Big Bazaar",
                                        date: "2026-11-10",
                                        totalAmount: Decimal(string: "560.5")!,
                                        taxAmount: 28,
                                        currency: "INR",
                                        category: .shopping,
                                        isSubscription: false)

    override func setUp() async throws {
        // Keep a strong reference to the container, or the context crashes.
        container = try ModelContainer(for: SavedExpense.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = container.mainContext
    }

    override func tearDown() async throws {
        context = nil
        container = nil
    }

    private func testImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        }
    }

    private func allSaved() throws -> [SavedExpense] {
        try context.fetch(FetchDescriptor<SavedExpense>())
    }

    private func scannedViewModel() async -> ExpenseScannerViewModel {
        let vm = ExpenseScannerViewModel(service: MockService(.success(sample)))
        await vm.analyzeReceipt(image: testImage())
        return vm
    }

    func testSavePersistsExpenseWithThumbnail() async throws {
        let vm = await scannedViewModel()

        try vm.save(in: context)

        let saved = try allSaved()
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.merchantName, "Big Bazaar")
        XCTAssertEqual(saved.first?.totalAmount, Decimal(string: "560.5"))
        XCTAssertEqual(saved.first?.currency, "INR")
        XCTAssertNotNil(saved.first?.thumbnailData)
        XCTAssertTrue(vm.isReviewed)
    }

    func testSavingTwiceInsertsOnlyOnce() async throws {
        let vm = await scannedViewModel()
        try vm.save(in: context)
        try vm.save(in: context)
        XCTAssertEqual(try allSaved().count, 1)
    }

    func testEditedDraftIsWhatGetsSaved() async throws {
        let vm = await scannedViewModel()
        var edited = try XCTUnwrap(vm.draft)
        edited.merchantName = "Corrected Name"
        edited.totalText = "600"
        edited.category = .food
        vm.updateDraft(edited)

        try vm.save(in: context)

        let saved = try XCTUnwrap(allSaved().first)
        XCTAssertEqual(saved.merchantName, "Corrected Name")
        XCTAssertEqual(saved.totalAmount, 600)
        XCTAssertEqual(saved.category, .food)
    }

    func testInvalidDraftThrowsAndSavesNothing() async throws {
        let vm = await scannedViewModel()
        var bad = try XCTUnwrap(vm.draft)
        bad.totalText = "abc"
        vm.updateDraft(bad)

        XCTAssertThrowsError(try vm.save(in: context)) { error in
            XCTAssertEqual(error as? ExpenseDraft.ValidationError, .invalidTotal)
        }
        XCTAssertEqual(try allSaved().count, 0)
        XCTAssertFalse(vm.isReviewed)
    }

    func testApplyEditToSavedExpense() throws {
        let draft = ExpenseDraft(receipt: sample)
        let expense = try XCTUnwrap(SavedExpense.make(from: draft, thumbnailData: nil))
        context.insert(expense)

        var edited = draft
        edited.merchantName = "Renamed"
        edited.currency = "usd"
        XCTAssertTrue(expense.apply(edited))
        XCTAssertEqual(expense.merchantName, "Renamed")
        XCTAssertEqual(expense.currency, "USD")

        var invalid = edited
        invalid.totalText = "0"
        XCTAssertFalse(expense.apply(invalid))
        XCTAssertEqual(expense.merchantName, "Renamed")   // unchanged
    }
}
