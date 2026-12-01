//
//  CSVExport.swift
//  AIExpenseTracker
//

import Foundation
import CoreTransferable
import UniformTypeIdentifiers

enum CSVExporter {
    static let header = ["Date", "Merchant", "Category", "Currency", "Total", "Tax", "Subscription"]

    /// RFC 4180 style CSV (CRLF line endings), oldest expense first.
    static func csv(from items: [ExpenseSnapshot]) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let rows = items
            .sorted { $0.date < $1.date }
            .map { item in
                [formatter.string(from: item.date),
                 item.merchantName,
                 item.category.rawValue,
                 item.currency,
                 String(describing: item.total),
                 String(describing: item.tax),
                 item.isSubscription ? "Yes" : "No"]
            }

        return ([header] + rows)
            .map { $0.map(escape).joined(separator: ",") }
            .joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes fields containing commas, quotes or newlines, and neutralizes spreadsheet formula injection:
    /// a merchant named "=HYPERLINK(...)" would otherwise execute when opened in Excel or Sheets.
    static func escape(_ field: String) -> String {
        var value = field
        if let first = value.first, "=+-@\t\r".contains(first) {
            value = "'" + value
        }
        if value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            value = "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}

/// Lets ShareLink hand the CSV to Files, Mail, AirDrop, Sheets and so on.
struct CSVDocument: Transferable {
    let text: String
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { document in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(document.filename)
            // UTF-8 BOM so Excel shows Telugu/Hindi merchant names correctly.
            try Data(("\u{FEFF}" + document.text).utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
