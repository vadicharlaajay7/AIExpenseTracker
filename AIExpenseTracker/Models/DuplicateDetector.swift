//
//  DuplicateDetector.swift
//  AIExpenseTracker
//
//  Flags a receipt that is probably already in History. Pure functions over plain values, so the
//  rules are unit-tested without SwiftData.
//
//  A pair is a duplicate when ALL of these hold:
//    1. same currency and exactly the same total
//    2. dates at most 1 day apart (scan time zones and AI date misreads of one day are common)
//    3. merchant names are similar after normalisation ("BIG BAZAAR PVT LTD" == "Big Bazaar")
//
//  A monthly subscription is NOT a duplicate: same merchant and amount, but about 30 days apart.
//  Two identical purchases on the same day are flagged too; the user can choose "Save Anyway".
//

import Foundation

// MARK: - Merchant matching
enum MerchantMatcher {
    private static let stopWords: Set<String> = ["pvt", "ltd", "limited", "private", "inc", "llc", "co", "corp", "the"]

    /// Lowercase, punctuation to spaces, legal suffixes removed: "McDonald's Pvt. Ltd." -> "mcdonald s"
    static func normalize(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(.nonBaseCharacters)   // letters, digits and marks (keeps Telugu/Hindi)
        var cleaned = ""
        for scalar in name.lowercased().unicodeScalars {
            cleaned.unicodeScalars.append(allowed.contains(scalar) ? scalar : " ")
        }
        return cleaned
            .split(separator: " ")
            .map(String.init)
            .filter { !stopWords.contains($0) }
            .joined(separator: " ")
    }

    /// 0...1. Identical after removing spaces = 1, one name inside the other = 0.9, otherwise edit-distance ratio.
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = normalize(a)
        let y = normalize(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }

        let compactX = x.replacingOccurrences(of: " ", with: "")
        let compactY = y.replacingOccurrences(of: " ", with: "")
        if compactX == compactY { return 1 }
        if min(compactX.count, compactY.count) >= 4, compactX.contains(compactY) || compactY.contains(compactX) {
            return 0.9
        }
        return max(ratio(x, y), ratio(compactX, compactY))
    }

    private static func ratio(_ a: String, _ b: String) -> Double {
        let longest = max(a.count, b.count)
        guard longest > 0 else { return 1 }
        return 1 - Double(levenshtein(Array(a), Array(b))) / Double(longest)
    }

    private static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for (i, charA) in a.enumerated() {
            var current = [i + 1]
            for (j, charB) in b.enumerated() {
                current.append(min(previous[j + 1] + 1,                      // deletion
                                   current[j] + 1,                           // insertion
                                   previous[j] + (charA == charB ? 0 : 1)))  // substitution
            }
            previous = current
        }
        return previous[b.count]
    }
}

// MARK: - Duplicate detection
struct DuplicateMatch: Equatable {
    enum Confidence: Equatable {
        case exact      // same day and (almost) the same merchant name
        case likely     // one day apart, or a slightly different merchant spelling
    }

    let existing: ExpenseSnapshot
    let confidence: Confidence
    let merchantSimilarity: Double
    let dayDifference: Int
}

enum DuplicateDetector {
    static let merchantThreshold = 0.8
    static let exactSimilarity = 0.95
    static let maxDayDifference = 1

    /// Compares two expenses. Returns nil when they are not duplicates.
    static func compare(_ candidate: ExpenseSnapshot,
                        _ existing: ExpenseSnapshot,
                        calendar: Calendar = .current) -> DuplicateMatch? {
        guard candidate.currency.uppercased() == existing.currency.uppercased(),
              candidate.total == existing.total else { return nil }

        let start = calendar.startOfDay(for: candidate.date)
        let end = calendar.startOfDay(for: existing.date)
        let days = abs(calendar.dateComponents([.day], from: start, to: end).day ?? Int.max)
        guard days <= maxDayDifference else { return nil }

        let similarity = MerchantMatcher.similarity(candidate.merchantName, existing.merchantName)
        guard similarity >= merchantThreshold else { return nil }

        let confidence: DuplicateMatch.Confidence =
            (days == 0 && similarity >= exactSimilarity) ? .exact : .likely
        return DuplicateMatch(existing: existing, confidence: confidence,
                              merchantSimilarity: similarity, dayDifference: days)
    }

    /// Existing expenses that look like the receipt about to be saved, best match first.
    static func findDuplicates(of draft: ExpenseDraft,
                               in existing: [ExpenseSnapshot],
                               calendar: Calendar = .current) -> [DuplicateMatch] {
        guard let candidate = draft.snapshot else { return [] }
        return existing
            .compactMap { compare(candidate, $0, calendar: calendar) }
            .sorted {
                if ($0.confidence == .exact) != ($1.confidence == .exact) { return $0.confidence == .exact }
                if $0.dayDifference != $1.dayDifference { return $0.dayDifference < $1.dayDifference }
                return $0.merchantSimilarity > $1.merchantSimilarity
            }
    }

    /// Indices of every expense that has a duplicate partner in the list (both sides of a pair).
    /// Buckets by currency and total first, so it stays fast with thousands of receipts.
    static func duplicateIndices(in items: [ExpenseSnapshot], calendar: Calendar = .current) -> Set<Int> {
        var buckets: [String: [Int]] = [:]
        for (index, item) in items.enumerated() {
            buckets["\(item.currency.uppercased())|\(item.total)", default: []].append(index)
        }

        var flagged = Set<Int>()
        for indices in buckets.values where indices.count > 1 {
            for (offset, first) in indices.enumerated() {
                for second in indices[(offset + 1)...] where compare(items[first], items[second], calendar: calendar) != nil {
                    flagged.insert(first)
                    flagged.insert(second)
                }
            }
        }
        return flagged
    }
}

extension ExpenseDraft {
    /// nil when the total can't be parsed yet.
    var snapshot: ExpenseSnapshot? {
        guard let total else { return nil }
        return ExpenseSnapshot(merchantName: merchantName,
                               date: date,
                               total: total,
                               tax: tax ?? 0,
                               currency: currencyCode,
                               category: category,
                               isSubscription: isSubscription)
    }
}
