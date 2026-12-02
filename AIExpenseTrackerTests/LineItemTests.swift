import XCTest
@testable import AIExpenseTracker

final class LineItemTests: XCTestCase {

    private func envelope(_ text: String) -> Data {
        let obj: [String: Any] = ["candidates": [["content": ["parts": [["text": text]]], "finishReason": "STOP"]]]
        return try! JSONSerialization.data(withJSONObject: obj)
    }

    private let withItems = #"""
    {"merchantName":"Big Bazaar","date":"2026-11-10","totalAmount":96.5,"taxAmount":0,"currency":"INR",
     "category":"Shopping","isSubscription":false,
     "items":[{"name":"Milk","quantity":2,"price":56},{"name":"Bread","quantity":1,"price":40.5}]}
    """#

    func testParserReadsLineItems() throws {
        let receipt = try ExpenseResponseParser.parse(envelope(withItems))
        XCTAssertEqual(receipt.items?.count, 2)
        XCTAssertEqual(receipt.items?[0].name, "Milk")
        XCTAssertEqual(receipt.items?[0].quantity, 2)
        XCTAssertEqual(receipt.items?[1].price, Decimal(string: "40.5"))
    }

    func testReceiptWithoutItemsStillParses() throws {
        let json = #"{"merchantName":"X","date":"2026-11-10","totalAmount":10,"taxAmount":0,"currency":"INR","category":"Food","isSubscription":false}"#
        let receipt = try ExpenseResponseParser.parse(envelope(json))
        XCTAssertNil(receipt.items)
    }

    func testCleanedDropsBlankNamesBadQuantitiesAndNegativePrices() {
        let items = [LineItem(name: "Milk", quantity: 1, price: 28),
                     LineItem(name: "   ", quantity: 1, price: 10),
                     LineItem(name: "Free sample", quantity: 0, price: 0),
                     LineItem(name: "Refund?", quantity: 1, price: -5)]
        XCTAssertEqual(LineItem.cleaned(items).map(\.name), ["Milk"])
    }

    func testCleanedCapsTheListAt60() {
        let many = (1...100).map { LineItem(name: "Item \($0)", quantity: 1, price: 1) }
        XCTAssertEqual(LineItem.cleaned(many).count, 60)
    }

    func testDraftCarriesCleanedItemsFromTheReceipt() throws {
        var receipt = try ExpenseResponseParser.parse(envelope(withItems))
        receipt.items?.append(LineItem(name: "", quantity: 1, price: 5))
        let draft = ExpenseDraft(receipt: receipt)
        XCTAssertEqual(draft.items.map(\.name), ["Milk", "Bread"])
    }

    func testItemsSurviveSavingAndEditing() throws {
        var draft = ExpenseDraft(receipt: try ExpenseResponseParser.parse(envelope(withItems)))
        let saved = try XCTUnwrap(SavedExpense.make(from: draft, thumbnailData: nil))
        XCTAssertEqual(saved.items, draft.items)

        draft.items.removeFirst()                                  // user deletes a wrong item
        XCTAssertTrue(saved.apply(draft))
        XCTAssertEqual(saved.items.map(\.name), ["Bread"])

        draft.items = []
        XCTAssertTrue(saved.apply(draft))
        XCTAssertTrue(saved.items.isEmpty)
        XCTAssertNil(saved.itemsData)
    }
}
