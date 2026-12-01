import XCTest
@testable import AIExpenseTracker

final class CSVExporterTests: XCTestCase {

    private func snapshot(_ merchant: String, day: Int, total: String,
                          category: ExpenseCategory = .food, subscription: Bool = false) -> ExpenseSnapshot {
        var components = DateComponents()
        components.year = 2026; components.month = 11; components.day = day; components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return ExpenseSnapshot(merchantName: merchant,
                               date: calendar.date(from: components)!,
                               total: Decimal(string: total)!,
                               tax: 5,
                               currency: "INR",
                               category: category,
                               isSubscription: subscription)
    }

    func testHeaderAndRowFormat() {
        let csv = CSVExporter.csv(from: [snapshot("Amul", day: 10, total: "560.5", subscription: true)])
        let lines = csv.components(separatedBy: "\r\n")

        XCTAssertEqual(lines[0], "Date,Merchant,Category,Currency,Total,Tax,Subscription")
        XCTAssertEqual(lines[1], "2026-11-10,Amul,Food,INR,560.5,5,Yes")
        XCTAssertEqual(lines[2], "")                      // file ends with CRLF
    }

    func testRowsAreSortedOldestFirst() {
        let csv = CSVExporter.csv(from: [snapshot("Later", day: 20, total: "1"),
                                         snapshot("Earlier", day: 2, total: "1")])
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertTrue(lines[1].contains("Earlier"))
        XCTAssertTrue(lines[2].contains("Later"))
    }

    func testCommasAndQuotesAreEscaped() {
        XCTAssertEqual(CSVExporter.escape("Smith, John"), "\"Smith, John\"")
        XCTAssertEqual(CSVExporter.escape("The \"Best\" Cafe"), "\"The \"\"Best\"\" Cafe\"")
        XCTAssertEqual(CSVExporter.escape("Plain"), "Plain")
    }

    func testFormulaInjectionIsNeutralized() {
        XCTAssertEqual(CSVExporter.escape("=HYPERLINK(\"http://evil\")"), "\"'=HYPERLINK(\"\"http://evil\"\")\"")
        XCTAssertEqual(CSVExporter.escape("+91 Store"), "'+91 Store")
        XCTAssertEqual(CSVExporter.escape("@SUM(A1)"), "'@SUM(A1)")
        XCTAssertEqual(CSVExporter.escape("-cmd"), "'-cmd")
    }

    func testNonLatinNamesSurvive() {
        let csv = CSVExporter.csv(from: [snapshot("కిరాణా స్టోర్", day: 3, total: "10")])
        XCTAssertTrue(csv.contains("కిరాణా స్టోర్"))
    }

    func testEmptyInputStillHasHeader() {
        XCTAssertEqual(CSVExporter.csv(from: []), "Date,Merchant,Category,Currency,Total,Tax,Subscription\r\n")
    }
}
