import XCTest
@testable import AIExpenseTracker

final class MerchantMatcherTests: XCTestCase {

    func testNormalizeLowercasesStripsPunctuationAndLegalSuffixes() {
        XCTAssertEqual(MerchantMatcher.normalize("BIG BAZAAR PVT. LTD."), "big bazaar")
        XCTAssertEqual(MerchantMatcher.normalize("McDonald's"), "mcdonald s")
        XCTAssertEqual(MerchantMatcher.normalize("  The   Coffee-House  "), "coffee house")
    }

    func testSameStoreWrittenDifferentlyScoresOne() {
        XCTAssertEqual(MerchantMatcher.similarity("Big Bazaar Pvt Ltd", "Big Bazaar"), 1)
        XCTAssertEqual(MerchantMatcher.similarity("BIG BAZAAR", "Big Bazaar"), 1)
        XCTAssertEqual(MerchantMatcher.similarity("DMart", "D-Mart"), 1)
        XCTAssertEqual(MerchantMatcher.similarity("McDonalds", "McDonald's"), 1)
        XCTAssertEqual(MerchantMatcher.similarity("Netflix", "NETFLIX "), 1)
    }

    func testOneNameInsideTheOtherScoresPointNine() {
        XCTAssertEqual(MerchantMatcher.similarity("Amul", "Amul Milk Parlour"), 0.9, accuracy: 0.0001)
        XCTAssertEqual(MerchantMatcher.similarity("Ratnadeep Supermarket", "Ratnadeep"), 0.9, accuracy: 0.0001)
    }

    func testSmallTyposStillMatch() {
        XCTAssertGreaterThanOrEqual(MerchantMatcher.similarity("Big Bazaar", "Big Bazar"), DuplicateDetector.merchantThreshold)
    }

    func testDifferentStoresStayBelowTheThreshold() {
        XCTAssertLessThan(MerchantMatcher.similarity("Reliance Fresh", "Reliance Smart"), DuplicateDetector.merchantThreshold)
        XCTAssertLessThan(MerchantMatcher.similarity("Star Bazaar", "Star Bucks"), DuplicateDetector.merchantThreshold)
        XCTAssertEqual(MerchantMatcher.similarity("Swiggy", "Zomato"), 0, accuracy: 0.0001)
    }

    func testEmptyNamesNeverMatch() {
        XCTAssertEqual(MerchantMatcher.similarity("", "Big Bazaar"), 0)
        XCTAssertEqual(MerchantMatcher.similarity("Pvt Ltd", "Big Bazaar"), 0)   // nothing left after normalising
    }

    func testTeluguNamesAreKeptAndCompared() {
        XCTAssertEqual(MerchantMatcher.similarity("కిరాణా స్టోర్", "కిరాణా స్టోర్"), 1)
        XCTAssertFalse(MerchantMatcher.normalize("కిరాణా స్టోర్").isEmpty)
    }
}

final class DuplicateDetectorTests: XCTestCase {

    // Fixed calendar so results never depend on the machine's time zone.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private func snapshot(_ merchant: String, _ y: Int, _ m: Int, _ d: Int, _ total: String,
                          currency: String = "INR") -> ExpenseSnapshot {
        ExpenseSnapshot(merchantName: merchant, date: date(y, m, d), total: Decimal(string: total)!,
                        tax: 0, currency: currency, category: .shopping, isSubscription: false)
    }

    private func draft(_ merchant: String, _ y: Int, _ m: Int, _ d: Int, _ total: String,
                       currency: String = "INR") -> ExpenseDraft {
        ExpenseDraft(merchantName: merchant, date: date(y, m, d), totalText: total, taxText: "0",
                     currency: currency, category: .shopping, isSubscription: false)
    }

    private func matches(_ draft: ExpenseDraft, in existing: [ExpenseSnapshot]) -> [DuplicateMatch] {
        DuplicateDetector.findDuplicates(of: draft, in: existing, calendar: calendar)
    }

    // MARK: should match
    func testSameReceiptTwiceIsAnExactDuplicate() {
        let result = matches(draft("Big Bazaar", 2026, 11, 10, "560.50"),
                             in: [snapshot("Big Bazaar", 2026, 11, 10, "560.5")])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.confidence, .exact)
        XCTAssertEqual(result.first?.dayDifference, 0)
    }

    func testMerchantFormattingDifferencesStillMatch() {
        let result = matches(draft("BIG BAZAAR PVT LTD", 2026, 11, 10, "560.50"),
                             in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")])
        XCTAssertEqual(result.first?.confidence, .exact)
    }

    func testOneDayApartIsLikelyNotExact() {
        let result = matches(draft("Big Bazaar", 2026, 11, 11, "560.50"),
                             in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")])
        XCTAssertEqual(result.first?.confidence, .likely)
        XCTAssertEqual(result.first?.dayDifference, 1)
    }

    func testSlightlyDifferentSpellingIsLikely() {
        let result = matches(draft("Amul", 2026, 11, 10, "90"),
                             in: [snapshot("Amul Milk Parlour", 2026, 11, 10, "90")])
        XCTAssertEqual(result.first?.confidence, .likely)      // similarity 0.9 is below the 0.95 "exact" bar
    }

    // MARK: should NOT match
    func testTwoDaysApartIsNotADuplicate() {
        XCTAssertTrue(matches(draft("Big Bazaar", 2026, 11, 12, "560.50"),
                              in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")]).isEmpty)
    }

    func testDifferentTotalIsNotADuplicate() {
        XCTAssertTrue(matches(draft("Big Bazaar", 2026, 11, 10, "560.51"),
                              in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")]).isEmpty)
    }

    func testDifferentCurrencyIsNotADuplicate() {
        XCTAssertTrue(matches(draft("Big Bazaar", 2026, 11, 10, "560.50", currency: "USD"),
                              in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")]).isEmpty)
    }

    func testDifferentStoreWithSameTotalAndDayIsNotADuplicate() {
        XCTAssertTrue(matches(draft("Reliance Fresh", 2026, 11, 10, "560.50"),
                              in: [snapshot("Reliance Smart", 2026, 11, 10, "560.50")]).isEmpty)
    }

    func testMonthlySubscriptionIsNotADuplicate() {
        XCTAssertTrue(matches(draft("Netflix", 2026, 12, 5, "199"),
                              in: [snapshot("Netflix", 2026, 11, 5, "199")]).isEmpty)
    }

    func testDraftWithUnreadableTotalFindsNothing() {
        XCTAssertTrue(matches(draft("Big Bazaar", 2026, 11, 10, "abc"),
                              in: [snapshot("Big Bazaar", 2026, 11, 10, "560.50")]).isEmpty)
    }

    // MARK: ordering
    func testExactMatchesComeBeforeLikelyOnes() {
        let existing = [snapshot("Big Bazaar", 2026, 11, 9, "100"),      // likely (1 day)
                        snapshot("Big Bazaar", 2026, 11, 10, "100")]     // exact
        let result = matches(draft("Big Bazaar", 2026, 11, 10, "100"), in: existing)
        XCTAssertEqual(result.map(\.confidence), [.exact, .likely])
    }

    // MARK: History badges
    func testDuplicateIndicesFlagBothSidesOfAPairOnly() {
        let items = [snapshot("Big Bazaar", 2026, 11, 10, "560.50"),     // 0  duplicate of 2
                     snapshot("Netflix", 2026, 11, 5, "199"),            // 1  alone
                     snapshot("BIG BAZAAR", 2026, 11, 10, "560.50"),     // 2  duplicate of 0
                     snapshot("Netflix", 2026, 12, 5, "199"),            // 3  a month later: not a duplicate
                     snapshot("Spencers", 2026, 11, 10, "560.50")]       // 4  same total and day, different store
        XCTAssertEqual(DuplicateDetector.duplicateIndices(in: items, calendar: calendar), [0, 2])
    }

    func testDuplicateIndicesCatchesTwoDuplicatesInALargerGroupOfEqualTotals() {
        let items = [snapshot("Alpha Store", 2026, 11, 10, "100"),
                     snapshot("Beta Mart", 2026, 11, 10, "100"),
                     snapshot("Alpha Store", 2026, 11, 10, "100")]
        XCTAssertEqual(DuplicateDetector.duplicateIndices(in: items, calendar: calendar), [0, 2])
    }

    func testNoDuplicatesGivesEmptySet() {
        XCTAssertTrue(DuplicateDetector.duplicateIndices(in: [], calendar: calendar).isEmpty)
        XCTAssertTrue(DuplicateDetector.duplicateIndices(in: [snapshot("A Store", 2026, 11, 10, "1")],
                                                         calendar: calendar).isEmpty)
    }
}
