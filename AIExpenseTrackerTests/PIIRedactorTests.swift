import XCTest
@testable import AIExpenseTracker

/// These cases were first run against a JavaScript prototype of the same patterns, then ported here.
final class PIIRedactorTests: XCTestCase {

    private func redacted(_ text: String) -> String { PIIRedactor.redact(text).text }

    func testMasksPersonalData() {
        let cases: [(input: String, expected: String)] = [
            ("Mail us: billing@bigbazaar.co.in today", "Mail us: [EMAIL] today"),
            ("john.doe+shop@example.com", "[EMAIL]"),
            ("Paid via ajay.kumar@oksbi", "Paid via [UPI]"),
            ("Card 4111 1111 1111 1111 approved", "Card [CARD] approved"),
            ("4111-1111-1111-1111", "[CARD]"),
            ("5500000000000004", "[CARD]"),
            ("4111 1111 1111 1112", "[CARD]"),                 // any 16 digits, valid checksum or not
            ("6011000990139424000", "[CARD]"),                 // 19 digits
            ("Card XXXX XXXX XXXX 1234", "Card [CARD]"),
            ("************1234", "[CARD]"),
            ("**** **** **** 5678", "[CARD]"),
            ("UID 2345 6789 0123", "UID [AADHAAR]"),
            ("PAN ABCDE1234F", "PAN [PAN]"),
            ("Ph 9876543210", "Ph [PHONE]"),
            ("Call +91 98765 43210 now", "Call [PHONE] now"),
            ("91-9876543210", "[PHONE]"),
            ("098765 43210", "[PHONE]"),
            ("Tel 040-23456789", "Tel [PHONE]"),
            ("Call (415) 555-2671", "Call [PHONE]"),
            ("415-555-2671", "[PHONE]"),
            ("+44 20 7946 0958", "[PHONE]"),
            ("+1 (415) 555-2671", "[PHONE]"),
            ("a@b.com 9876543210 4111111111111111", "[EMAIL] [PHONE] [CARD]")
        ]
        for (input, expected) in cases {
            XCTAssertEqual(redacted(input), expected, "Input: \(input)")
        }
    }

    func testKeepsEverythingTheExtractionNeeds() {
        let untouched = [
            "Total: Rs 1,250.00", "₹560.50", "Qty 2 x 125.50 = 251.00", "Date 2026-12-01 18:45:30", "01/12/2026",
            "INV-2026-000123", "GSTIN 36ABCDE1234F1Z5", "Tax 5% 28.00", "Amul Milk 500ml 28.00", "Bill No 10234",
            "Item 1234 x 3", "Change 1,000.00", "Table 12 Order 4587", "Subtotal 12345.67",
            "Phone [PHONE] ok", "Card ending 1234"
        ]
        for text in untouched {
            XCTAssertEqual(redacted(text), text, "Should not change: \(text)")
        }
    }

    func testReportsWhatWasMasked() {
        let result = PIIRedactor.redact("a@b.com 9876543210 4111111111111111 x@y.org")
        XCTAssertEqual(result.counts[.email], 2)
        XCTAssertEqual(result.counts[.phone], 1)
        XCTAssertEqual(result.counts[.card], 1)
        XCTAssertEqual(result.totalRedactions, 4)
    }

    func testMultiLineReceiptKeepsLayoutAndAmounts() {
        let receipt = """
        BIG BAZAAR
        Ph: 040-23456789
        Milk 2 x 28.00   56.00
        Total 56.00
        Card **** **** **** 4242
        """
        let expected = """
        BIG BAZAAR
        Ph: [PHONE]
        Milk 2 x 28.00   56.00
        Total 56.00
        Card [CARD]
        """
        XCTAssertEqual(redacted(receipt), expected)
    }

    func testNoDigitsOfACardSurvive() {
        let output = redacted("Paid 4111 1111 1111 1111 on card")
        XCTAssertFalse(output.contains("4111"))
        XCTAssertFalse(output.contains("1111"))
    }

    func testRedactionIsIdempotent() {
        let once = redacted("a@b.com 9876543210 4111111111111111")
        XCTAssertEqual(redacted(once), once)
    }

    func testPlainAndEmptyTextAreUnchanged() {
        XCTAssertEqual(redacted(""), "")
        XCTAssertEqual(PIIRedactor.redact("Just a note").totalRedactions, 0)
    }
}
