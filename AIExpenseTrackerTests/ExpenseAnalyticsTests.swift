import XCTest
@testable import AIExpenseTracker

final class ExpenseAnalyticsTests: XCTestCase {

    // Fixed calendar and "now" so results never depend on the machine's time zone or date.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    private var now: Date { date(2026, 12, 1) }

    private func item(_ merchant: String, _ y: Int, _ m: Int, _ d: Int, _ total: String,
                      currency: String = "INR",
                      category: ExpenseCategory = .food,
                      subscription: Bool = false) -> ExpenseSnapshot {
        ExpenseSnapshot(merchantName: merchant, date: date(y, m, d), total: Decimal(string: total)!,
                        tax: 0, currency: currency, category: category, isSubscription: subscription)
    }

    // MARK: currencies
    func testCurrenciesAreOrderedByUsage() {
        let items = [item("A", 2026, 12, 1, "10"), item("B", 2026, 12, 2, "10"),
                     item("C", 2026, 12, 3, "10", currency: "USD")]
        XCTAssertEqual(ExpenseAnalytics.currencies(in: items), ["INR", "USD"])
    }

    // MARK: period filter
    func testPeriodFilterBoundaries() {
        let items = [item("Dec", 2026, 12, 5, "10"),
                     item("Nov", 2026, 11, 20, "10"),
                     item("Oct", 2026, 10, 3, "10"),
                     item("Sep", 2026, 9, 30, "10"),
                     item("Other currency", 2026, 12, 5, "10", currency: "USD")]

        func merchants(_ period: ExpenseAnalytics.Period) -> [String] {
            ExpenseAnalytics.filter(items, currency: "INR", period: period, now: now, calendar: calendar)
                .map(\.merchantName)
        }
        XCTAssertEqual(merchants(.thisMonth), ["Dec"])
        XCTAssertEqual(Set(merchants(.last3Months)), ["Dec", "Nov", "Oct"])
        XCTAssertEqual(Set(merchants(.all)), ["Dec", "Nov", "Oct", "Sep"])
    }

    // MARK: category totals
    func testCategoryTotalsSumSortAndIgnoreOtherCurrencies() {
        let items = [item("A", 2026, 12, 1, "100", category: .food),
                     item("B", 2026, 12, 2, "50.5", category: .food),
                     item("C", 2026, 12, 3, "300", category: .travel),
                     item("D", 2026, 12, 4, "999", currency: "USD", category: .health)]
        let totals = ExpenseAnalytics.categoryTotals(items, currency: "INR")

        XCTAssertEqual(totals.map(\.category), [.travel, .food])
        XCTAssertEqual(totals.first?.total, 300)
        XCTAssertEqual(totals.last?.total, Decimal(string: "150.5"))
    }

    // MARK: monthly totals
    func testMonthlyTotalsAreContinuousAndOrdered() {
        let items = [item("A", 2026, 12, 5, "100"), item("B", 2026, 12, 20, "50"),
                     item("C", 2026, 10, 3, "30"), item("Old", 2026, 1, 3, "999")]
        let months = ExpenseAnalytics.monthlyTotals(items, currency: "INR", months: 6, now: now, calendar: calendar)

        XCTAssertEqual(months.count, 6)
        XCTAssertEqual(calendar.component(.month, from: months.first!.month), 7)    // July
        XCTAssertEqual(calendar.component(.month, from: months.last!.month), 12)    // December
        XCTAssertEqual(months.last?.total, 150)
        XCTAssertEqual(months[3].total, 30)                                          // October
        XCTAssertEqual(months[4].total, 0)                                           // November: empty month kept
        XCTAssertFalse(months.contains { $0.total == 999 })                          // January is outside the window
    }

    // MARK: recurring
    func testRecurringChargesGroupByMerchantAndUseLatestPrice() {
        let items = [item("Netflix", 2026, 10, 5, "150", subscription: true),
                     item("NETFLIX ", 2026, 11, 5, "199", subscription: true),
                     item("Spotify", 2026, 11, 8, "119", subscription: true),
                     item("Groceries", 2026, 11, 9, "800"),
                     item("Hotstar", 2026, 11, 9, "10", currency: "USD", subscription: true)]
        let charges = ExpenseAnalytics.recurringCharges(items, currency: "INR")

        XCTAssertEqual(charges.count, 2)
        XCTAssertEqual(charges[0].merchant, "NETFLIX ")           // newest spelling, highest price first
        XCTAssertEqual(charges[0].latestAmount, 199)
        XCTAssertEqual(charges[0].chargeCount, 2)
        XCTAssertEqual(charges[1].merchant, "Spotify")
        XCTAssertEqual(ExpenseAnalytics.estimatedMonthlyTotal(charges), 318)
    }

    func testNoSubscriptionsGivesEmptyList() {
        XCTAssertTrue(ExpenseAnalytics.recurringCharges([item("A", 2026, 12, 1, "10")], currency: "INR").isEmpty)
    }
}
