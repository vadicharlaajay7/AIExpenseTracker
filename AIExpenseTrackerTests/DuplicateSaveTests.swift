import XCTest
import SwiftData
import UIKit
@testable import AIExpenseTracker

/// End to end: scan -> Save -> duplicate warning, using an in-memory SwiftData store.
@MainActor
final class DuplicateSaveTests: XCTestCase {

    private final class MockService: ExpenseExtracting {
        let receipt: ExpenseReceipt
        init(_ receipt: ExpenseReceipt) { self.receipt = receipt }
        func extractExpense(from image: UIImage,
                            onStage: @escaping @Sendable (ScanStage) -> Void) async throws -> ExpenseReceipt {
            receipt
        }
    }

    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() async throws {
        container = try ModelContainer(for: SavedExpense.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = container.mainContext
    }

    override func tearDown() async throws {
        context = nil
        container = nil
    }

    private func receipt(merchant: String = "Big Bazaar", date: String = "2026-11-10",
                         total: String = "560.5") -> ExpenseReceipt {
        ExpenseReceipt(merchantName: merchant, date: date, totalAmount: Decimal(string: total)!,
                       taxAmount: 28, currency: "INR", category: .shopping, isSubscription: false)
    }

    private func scanned(_ receipt: ExpenseReceipt) async -> ExpenseScannerViewModel {
        let vm = ExpenseScannerViewModel(service: MockService(receipt))
        await vm.analyzeReceipt(image: UIImage())
        return vm
    }

    private func savedCount() throws -> Int {
        try context.fetch(FetchDescriptor<SavedExpense>()).count
    }

    func testFirstSaveHasNothingToCompareWith() async throws {
        let vm = await scanned(receipt())
        let outcome = try vm.save(in: context)
        XCTAssertEqual(outcome, .saved)
        XCTAssertEqual(try savedCount(), 1)
    }

    func testScanningTheSameReceiptTwiceIsFlaggedAndNotSaved() async throws {
        try await scanned(receipt()).save(in: context)

        let second = await scanned(receipt())
        let outcome = try second.save(in: context)

        guard case .duplicateFound(let matches) = outcome else { return XCTFail("Expected a duplicate warning") }
        XCTAssertEqual(matches.first?.confidence, .exact)
        XCTAssertEqual(matches.first?.existing.merchantName, "Big Bazaar")
        XCTAssertEqual(try savedCount(), 1)                      // nothing was inserted
        XCTAssertFalse(second.isReviewed)
        XCTAssertFalse(second.duplicateMatches.isEmpty)
    }

    func testSaveAnywayInsertsTheSecondCopy() async throws {
        try await scanned(receipt()).save(in: context)
        let second = await scanned(receipt())
        try second.save(in: context)                             // warning, not saved

        let outcome = try second.save(in: context, allowDuplicate: true)

        XCTAssertEqual(outcome, .saved)
        XCTAssertEqual(try savedCount(), 2)
        XCTAssertTrue(second.isReviewed)
        XCTAssertTrue(second.duplicateMatches.isEmpty)
    }

    func testMerchantSpellingDifferenceIsStillCaught() async throws {
        try await scanned(receipt(merchant: "Big Bazaar")).save(in: context)
        let outcome = try await scanned(receipt(merchant: "BIG BAZAAR PVT LTD")).save(in: context)
        guard case .duplicateFound = outcome else { return XCTFail("Expected a duplicate warning") }
    }

    func testDifferentAmountIsSavedNormally() async throws {
        try await scanned(receipt(total: "560.5")).save(in: context)
        let outcome = try await scanned(receipt(total: "99")).save(in: context)
        XCTAssertEqual(outcome, .saved)
        XCTAssertEqual(try savedCount(), 2)
    }

    func testSameMerchantAndAmountAMonthLaterIsARecurringChargeNotADuplicate() async throws {
        try await scanned(receipt(merchant: "Netflix", date: "2026-11-05", total: "199")).save(in: context)
        let outcome = try await scanned(receipt(merchant: "Netflix", date: "2026-12-05", total: "199")).save(in: context)
        XCTAssertEqual(outcome, .saved)
        XCTAssertEqual(try savedCount(), 2)
    }

    func testAnEditedDraftIsComparedNotTheOriginalScan() async throws {
        try await scanned(receipt(total: "560.5")).save(in: context)

        let second = await scanned(receipt(total: "99"))         // AI misread the total
        var corrected = try XCTUnwrap(second.draft)
        corrected.totalText = "560.50"                           // the user fixes it
        second.updateDraft(corrected)

        let outcome = try second.save(in: context)
        guard case .duplicateFound = outcome else { return XCTFail("Expected a duplicate warning") }
    }
}
