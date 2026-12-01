import XCTest
@testable import AIExpenseTracker

final class ExpenseDraftTests: XCTestCase {

    private func validDraft() -> ExpenseDraft {
        ExpenseDraft(merchantName: "Big Bazaar",
                     date: Date(),
                     totalText: "560.50",
                     taxText: "28",
                     currency: "inr",
                     category: .shopping,
                     isSubscription: false)
    }

    // MARK: parseAmount
    func testParseAmountAcceptsIndianFormatAndSymbols() {
        XCTAssertEqual(ExpenseDraft.parseAmount("1,234.50"), Decimal(string: "1234.5"))
        XCTAssertEqual(ExpenseDraft.parseAmount("₹560"), 560)
        XCTAssertEqual(ExpenseDraft.parseAmount(" $12.00 "), 12)
    }

    func testParseAmountRejectsGarbage() {
        XCTAssertNil(ExpenseDraft.parseAmount("12abc"))
        XCTAssertNil(ExpenseDraft.parseAmount(""))
        XCTAssertNil(ExpenseDraft.parseAmount("-5"))
        XCTAssertNil(ExpenseDraft.parseAmount("1.2.3"))
    }

    // MARK: validation
    func testValidDraftHasNoError() {
        XCTAssertNil(validDraft().validationError)
        XCTAssertEqual(validDraft().currencyCode, "INR")
    }

    func testEmptyMerchantIsInvalid() {
        var draft = validDraft()
        draft.merchantName = "   "
        XCTAssertEqual(draft.validationError, .emptyMerchant)
    }

    func testZeroOrBadTotalIsInvalid() {
        var draft = validDraft()
        draft.totalText = "0"
        XCTAssertEqual(draft.validationError, .invalidTotal)
        draft.totalText = "abc"
        XCTAssertEqual(draft.validationError, .invalidTotal)
    }

    func testTaxHigherThanTotalIsInvalid() {
        var draft = validDraft()
        draft.taxText = "900"
        XCTAssertEqual(draft.validationError, .taxExceedsTotal)
    }

    func testEmptyTaxCountsAsZero() {
        var draft = validDraft()
        draft.taxText = ""
        XCTAssertNil(draft.validationError)
        XCTAssertEqual(draft.tax, 0)
    }

    func testBadCurrencyIsInvalid() {
        var draft = validDraft()
        draft.currency = "IN"
        XCTAssertEqual(draft.validationError, .invalidCurrency)
        draft.currency = "12$"
        XCTAssertEqual(draft.validationError, .invalidCurrency)
    }

    // MARK: conversion
    func testDraftFromReceiptMapsFields() {
        let receipt = ExpenseReceipt(merchantName: "Amul",
                                     date: "2026-11-10",
                                     totalAmount: Decimal(string: "560.5")!,
                                     taxAmount: 28,
                                     currency: "INR",
                                     category: .food,
                                     isSubscription: true)
        let draft = ExpenseDraft(receipt: receipt)
        XCTAssertEqual(draft.merchantName, "Amul")
        XCTAssertEqual(draft.total, Decimal(string: "560.5"))
        XCTAssertEqual(draft.category, .food)
        XCTAssertTrue(draft.isSubscription)
        XCTAssertNil(draft.validationError)
    }
}
