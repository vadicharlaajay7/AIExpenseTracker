import XCTest
@testable import AIExpenseTracker

final class ExpenseResponseParserTests: XCTestCase {

    /// Wraps model text in the Gemini response envelope.
    private func envelope(_ text: String) -> Data {
        let obj: [String: Any] = [
            "candidates": [["content": ["parts": [["text": text]]], "finishReason": "STOP"]]
        ]
        return try! JSONSerialization.data(withJSONObject: obj)
    }

    private let validJSON = """
    {"merchantName":"Big Bazaar","date":"2026-11-10","totalAmount":560.5,"taxAmount":28,
     "currency":"INR","category":"Shopping","isSubscription":false}
    """

    func testParsesValidReceipt() throws {
        let r = try ExpenseResponseParser.parse(envelope(validJSON))
        XCTAssertEqual(r.merchantName, "Big Bazaar")
        XCTAssertEqual(r.currencyCode, "INR")
        XCTAssertEqual(r.category, .shopping)
        XCTAssertEqual(r.totalAmount, Decimal(string: "560.5"))
        XCTAssertNotNil(r.parsedDate)
    }

    func testStripsMarkdownFences() throws {
        let r = try ExpenseResponseParser.parse(envelope("```json\n\(validJSON)\n```"))
        XCTAssertEqual(r.merchantName, "Big Bazaar")
    }

    func testUnknownCategoryFallsBackToOther() throws {
        let json = validJSON.replacingOccurrences(of: "Shopping", with: "Groceries")
        let r = try ExpenseResponseParser.parse(envelope(json))
        XCTAssertEqual(r.category, .other)
    }

    func testMissingFieldThrowsBadJSON() {
        XCTAssertThrowsError(try ExpenseResponseParser.parse(envelope(#"{"merchantName":"X"}"#))) { error in
            guard case ExpenseServiceError.badJSON = error else { return XCTFail("Expected badJSON, got \(error)") }
        }
    }

    func testEmptyTextThrowsEmptyResponse() {
        XCTAssertThrowsError(try ExpenseResponseParser.parse(envelope(""))) { error in
            guard case ExpenseServiceError.emptyResponse = error else { return XCTFail("Expected emptyResponse, got \(error)") }
        }
    }

    func testBlockedPromptThrowsBlocked() {
        let data = Data(#"{"promptFeedback":{"blockReason":"SAFETY"}}"#.utf8)
        XCTAssertThrowsError(try ExpenseResponseParser.parse(data)) { error in
            guard case ExpenseServiceError.blocked = error else { return XCTFail("Expected blocked, got \(error)") }
        }
    }
}
