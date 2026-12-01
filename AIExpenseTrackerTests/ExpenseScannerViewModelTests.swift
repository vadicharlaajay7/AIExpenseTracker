import XCTest
import UIKit
@testable import AIExpenseTracker

@MainActor
final class ExpenseScannerViewModelTests: XCTestCase {

    private final class MockService: ExpenseExtracting {
        let result: Result<ExpenseReceipt, Error>
        private(set) var callCount = 0

        init(_ result: Result<ExpenseReceipt, Error>) { self.result = result }

        func extractExpense(from image: UIImage,
                            onStage: @escaping @Sendable (ScanStage) -> Void) async throws -> ExpenseReceipt {
            callCount += 1
            onStage(.analyzing)
            return try result.get()
        }
    }

    private let sample = ExpenseReceipt(
        merchantName: "Big Bazaar",
        date: "2026-11-10",
        totalAmount: Decimal(string: "560.5")!,
        taxAmount: 28,
        currency: "INR",
        category: .shopping,
        isSubscription: false
    )

    func testSuccessfulScanPublishesReceiptAndStopsLoading() async {
        let service = MockService(.success(sample))
        let vm = ExpenseScannerViewModel(service: service)

        await vm.analyzeReceipt(image: UIImage())

        XCTAssertEqual(vm.scannedExpense, sample)
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNotNil(vm.scanDuration)
        XCTAssertEqual(service.callCount, 1)
    }

    func testFailureShowsErrorAndNoReceipt() async {
        let vm = ExpenseScannerViewModel(service: MockService(.failure(ExpenseServiceError.emptyResponse)))

        await vm.analyzeReceipt(image: UIImage())

        XCTAssertNil(vm.scannedExpense)
        XCTAssertEqual(vm.errorMessage, ExpenseServiceError.emptyResponse.errorDescription)
        XCTAssertFalse(vm.isLoading)
    }

    func testNewScanResetsReviewedFlag() async {
        let vm = ExpenseScannerViewModel(service: MockService(.success(sample)))

        await vm.analyzeReceipt(image: UIImage())
        vm.isReviewed = true
        XCTAssertTrue(vm.isReviewed)

        await vm.analyzeReceipt(image: UIImage())
        XCTAssertFalse(vm.isReviewed)
    }

    func testResetClearsEverything() async {
        let vm = ExpenseScannerViewModel(service: MockService(.success(sample)))
        await vm.analyzeReceipt(image: UIImage())

        vm.reset()

        XCTAssertNil(vm.scannedExpense)
        XCTAssertNil(vm.selectedImage)
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
        XCTAssertFalse(vm.isReviewed)
    }
}
