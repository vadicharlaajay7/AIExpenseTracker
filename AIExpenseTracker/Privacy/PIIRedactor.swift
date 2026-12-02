//
//  PIIRedactor.swift
//  AIExpenseTracker
//
//  Masks personal data in OCR text ON THE DEVICE, before anything is sent to the Worker or to Gemini.
//  Over-masking is deliberate: a masked barcode costs nothing, a leaked card number costs a lot.
//
//  NOT covered: names, street addresses and free-text notes. Merchant names, items and amounts
//  are kept because the extraction needs them.
//

import Foundation

enum PIIKind: String, CaseIterable {
    case email = "EMAIL"
    case upi = "UPI"
    case card = "CARD"
    case aadhaar = "AADHAAR"
    case pan = "PAN"
    case phone = "PHONE"
}

struct RedactionResult: Equatable {
    let text: String
    let counts: [PIIKind: Int]
    var totalRedactions: Int { counts.values.reduce(0, +) }
}

enum PIIRedactor {

    private struct Rule {
        let kind: PIIKind
        let regex: NSRegularExpression
    }

    private static func rule(_ kind: PIIKind, _ pattern: String, ignoreCase: Bool = false) -> Rule {
        // Patterns are constants and are exercised by PIIRedactorTests, so a typo fails in tests, not in production.
        let regex = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
        return Rule(kind: kind, regex: regex)
    }

    /// ORDER MATTERS: e-mail before UPI, long digit runs (cards) before Aadhaar and phones.
    private static let rules: [Rule] = [
        rule(.email,   #"[A-Z0-9._%+\-]+@[A-Z0-9\-]+(?:\.[A-Z0-9\-]+)*\.[A-Z]{2,}"#, ignoreCase: true),
        rule(.upi,     #"(?<![\w.\-])[A-Z0-9._\-]{2,}@[A-Z]{2,}(?![\w.@])"#, ignoreCase: true),
        // Masked cards: XXXXXXXXXXXX1234, **** **** **** 1234, XXXX-XXXX-XXXX-1234
        rule(.card,    #"(?<![A-Z\d])[X*•#]{6,}\d{2,4}(?!\d)"#, ignoreCase: true),
        rule(.card,    #"(?<![A-Z\d])(?:[X*•#]{4}[ \-]){1,4}[X*•#]{0,4}\d{2,4}(?!\d)"#, ignoreCase: true),
        // Any 13-19 digit run, with optional spaces or dashes (no Luhn check: stricter is safer)
        rule(.card,    #"(?<!\d)\d(?:[ \-]?\d){12,18}(?!\d)"#),
        rule(.aadhaar, #"(?<!\d)[2-9]\d{3}[ \-]\d{4}[ \-]\d{4}(?!\d)"#),
        rule(.pan,     #"\b[A-Z]{5}\d{4}[A-Z]\b"#),
        // Phones: international, Indian mobile, Indian STD landline, US style
        rule(.phone,   #"(?<![\w+])\+\d{1,3}[ \-.]?\(?\d{1,4}\)?(?:[ \-.]?\d{2,4}){2,4}(?!\d)"#),
        rule(.phone,   #"(?<!\d)(?:(?:\+|00)?91[ \-]?|0)?[6-9]\d{4}[ \-]?\d{5}(?!\d)"#),
        rule(.phone,   #"(?<!\d)0\d{2,4}[ \-]?\d{3,4}[ \-]?\d{4}(?!\d)"#),
        rule(.phone,   #"(?<!\d)\(?\d{3}\)?[ .\-]\d{3}[ .\-]\d{4}(?!\d)"#)
    ]

    static func redact(_ text: String) -> RedactionResult {
        var output = text
        var counts: [PIIKind: Int] = [:]

        for rule in rules {
            let range = NSRange(output.startIndex..., in: output)
            let matches = rule.regex.matches(in: output, options: [], range: range)
            guard !matches.isEmpty else { continue }

            let mutable = NSMutableString(string: output)
            for match in matches.reversed() {                    // back to front keeps earlier ranges valid
                mutable.replaceCharacters(in: match.range, with: "[\(rule.kind.rawValue)]")
            }
            output = mutable as String
            counts[rule.kind, default: 0] += matches.count
        }
        return RedactionResult(text: output, counts: counts)
    }
}
