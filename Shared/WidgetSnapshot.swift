//  WidgetSnapshot.swift
//  expense

import Foundation

nonisolated struct WidgetSnapshot: Codable, Sendable {
    struct Category: Codable, Sendable, Identifiable {
        var name: String
        var symbol: String
        var colorHex: String
        var minor: Int
        var id: String { name }
    }

    struct Transaction: Codable, Sendable, Identifiable {
        var id: String
        var title: String
        var symbol: String
        var colorHex: String
        var minor: Int
        var isCredit: Bool
        var date: Date
    }

    struct Day: Codable, Sendable, Identifiable {
        var date: Date
        var minor: Int
        var id: Date { date }
    }

    var updated: Date
    var currency: String
    var monthStart: Date
    var monthEnd: Date?
    var spentMinor: Int
    var previousMinor: Int
    var receivedMinor: Int
    var todayMinor: Int
    var days: [Day]
    var categories: [Category]
    var recent: [Transaction]
    var budgetMinor: Int?
    /// Recurring payments still due this month.
    var committedMinor: Int?
    var budgetSpentMinor: Int { spentMinor + (committedMinor ?? 0) }

    static let groupID = "group.kian.expense"

    private static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appending(path: "widget-snapshot.json")
    }

    static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let url = Self.fileURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        if let data = try? encoder.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }

    var change: Double? {
        previousMinor > 0 ? Double(spentMinor - previousMinor) / Double(previousMinor) : nil
    }
}

nonisolated enum WidgetMoney {
    static func parts(_ minor: Int) -> (whole: String, fraction: String) {
        let absolute = abs(minor)
        let whole = (absolute / 1000).formatted(.number.grouping(.automatic))
        let fraction = String(format: ".%03d", absolute % 1000)
        return ((minor < 0 ? "-" : "") + whole, fraction)
    }

    static func plain(_ minor: Int) -> String {
        let parts = parts(minor)
        return parts.whole + parts.fraction
    }
}
