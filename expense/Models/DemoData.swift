//  DemoData.swift
//  expense

import Foundation
import SwiftData

enum DemoData {
    private struct Shop {
        let name: String
        let category: String?
        let range: ClosedRange<Double>
        let weight: Int
        let card: String
    }

    private static let mainCard = "420460******7985"
    private static let otherCard = "512345******2231"
    private static let account = "0319XXXXXXXX0015"

    private static let shops: [Shop] = [
        Shop(name: "ROYAL FOOD COURT LLC", category: "Food", range: 1.5...4.5, weight: 6, card: mainCard),
        Shop(name: "TALABAT", category: "Food", range: 3...9, weight: 4, card: mainCard),
        Shop(name: "STARBUCKS AVENUES MALL", category: "Food", range: 1.8...3.2, weight: 4, card: otherCard),
        Shop(name: "OTAXI SAOC", category: "Taxi", range: 1.2...4.0, weight: 6, card: mainCard),
        Shop(name: "LULU HYPERMARKET LLC", category: "Groceries", range: 6...28, weight: 3, card: mainCard),
        Shop(name: "CARREFOUR MUSCAT", category: "Groceries", range: 5...30, weight: 2, card: otherCard),
        Shop(name: "AL NAHDI PHARMACY", category: "Health", range: 2...11, weight: 1, card: mainCard),
        Shop(name: "VOX CINEMAS", category: "Fun", range: 4...9, weight: 1, card: otherCard),
        Shop(name: "H&M OMAN AVENUES", category: nil, range: 8...32, weight: 1, card: otherCard),
        Shop(name: "SHELL MUSCAT", category: nil, range: 5...12, weight: 2, card: mainCard),
    ]

    private struct Generator {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(UInt64(1) << 31)
        }
        mutating func int(_ range: ClosedRange<Int>) -> Int {
            range.lowerBound + min(Int(next() * Double(range.count)), range.count - 1)
        }
    }

    static func messages(days: Int = 400, now: Date = .now) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd/MM/yyyy HH:mm:ss"

        var random = Generator(state: 2026)
        var limit: [String: Double] = [mainCard: 600, otherCard: 400]
        var balance = 820.0
        var lines: [String] = []
        let weighted = shops.flatMap { shop in Array(repeating: shop, count: shop.weight) }

        for offset in stride(from: days, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now)) else { continue }
            let dayOfMonth = calendar.component(.day, from: day)

            func stamp(_ hour: Int, _ minute: Int) -> Date? {
                calendar.date(bySettingHour: hour, minute: minute, second: random.int(0...59), of: day)
            }

            if dayOfMonth == 25, let date = stamp(9, 5), date <= now {
                balance += 1100
                lines.append(String(format: "OMR %.3f has been credited to your a/c %@ on %@. New Available Balance is OMR %.3f.", 1100.0, account, formatter.string(from: date), balance))
                limit = [mainCard: 600, otherCard: 400]
            }
            if dayOfMonth == 1, let date = stamp(10, 30), date <= now {
                balance -= 280
                lines.append(String(format: "OMR %.3f is debited from your a/c %@ on %@. New Available Balance is OMR %.3f.", 280.0, account, formatter.string(from: date), balance))
            }
            if dayOfMonth == 12, let date = stamp(18, 10), date <= now {
                balance -= 14.5
                lines.append(String(format: "OMR %.3f is debited from your a/c %@ on %@. New Available Balance is OMR %.3f.", 14.5, account, formatter.string(from: date), balance))
            }

            for _ in 0..<random.int(0...3) {
                let shop = weighted[random.int(0...(weighted.count - 1))]
                guard let date = stamp(random.int(8...22), random.int(0...59)), date <= now else { continue }
                let amount = shop.range.lowerBound + random.next() * (shop.range.upperBound - shop.range.lowerBound)
                let amountRounded = (amount * 20).rounded() / 20
                limit[shop.card, default: 500] -= amountRounded
                lines.append(String(
                    format: "Card %@ used for OMR %.3f at %@ on %@. Available limit OMR %.3f.",
                    shop.card, amountRounded, shop.name, formatter.string(from: date), limit[shop.card] ?? 0
                ))
            }
        }
        return lines.joined(separator: "\n")
    }

    static func seed(_ context: ModelContext, now: Date = .now) {
        LedgerStore.seedIfNeeded(context)
        let importer = LedgerImporter(context: context)
        importer.importMessages(MessageParser.parseAll(messages(now: now)), sender: "BankMuscat")

        let categories = (try? context.fetch(FetchDescriptor<SpendCategory>())) ?? []
        for shop in shops {
            guard let name = shop.category else { continue }
            importer.merchant(named: shop.name).category = categories.first { $0.name == name }
        }
        let accounts = (try? context.fetch(FetchDescriptor<BankAccount>())) ?? []
        accounts.first { $0.number == account }?.nickname = "Salary account"

        seedPlan(context, now: now)
        try? context.save()
    }

    static func seedPlan(_ context: ModelContext, now: Date = .now) {
        guard (try? context.fetchCount(FetchDescriptor<SavingsGoal>())) == 0 else { return }
        let categories = (try? context.fetch(FetchDescriptor<SpendCategory>())) ?? []
        let calendar = Calendar.current
        func months(_ count: Int) -> Date? { calendar.date(byAdding: .month, value: count, to: now) }
        context.insert(SavingsGoal(name: "House deposit", symbol: "house", colorHex: "4F80EB", targetMinor: 5_000_000, savedMinor: 1_850_000, deadline: months(10), createdAt: months(-2) ?? now))
        context.insert(SavingsGoal(name: "Trip to Japan", symbol: "airplane", colorHex: "F2DC5D", targetMinor: 1_200_000, savedMinor: 780_000, deadline: months(5), createdAt: months(-7) ?? now))
        context.insert(SavingsGoal(name: "Master's course", symbol: "graduationcap", colorHex: "E0599B", targetMinor: 2_500_000, savedMinor: 300_000, deadline: months(8), createdAt: months(-4) ?? now))
        context.insert(Budget(limitMinor: 400_000, category: nil))
        for (name, limit) in [("Food", 60_000), ("Groceries", 90_000), ("Taxi", 25_000)] {
            if let category = categories.first(where: { $0.name == name }) {
                context.insert(Budget(limitMinor: limit, category: category))
            }
        }
        func monthly(day: Int) -> Date {
            var parts = calendar.dateComponents([.year, .month], from: months(-3) ?? now)
            parts.day = day
            return calendar.date(from: parts) ?? now
        }
        if let rent = categories.first(where: { $0.name == "Rent" }) {
            context.insert(RecurringPayment(name: "Rent", amountMinor: 280_000, frequency: .monthly, startDate: monthly(day: 1), symbol: "house", category: rent))
        }
        context.insert(RecurringPayment(name: "Internet", amountMinor: 14_500, frequency: .monthly, startDate: monthly(day: 12), symbol: "wifi", category: nil))
        context.insert(RecurringPayment(name: "Gym", amountMinor: 22_000, frequency: .monthly, startDate: monthly(day: 20), symbol: "dumbbell", category: nil))
        try? context.save()
    }
}
