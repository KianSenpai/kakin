//  expenseTests.swift
//  expenseTests
//  Created by Kian AliAkbari on 12/1/26.

import Foundation
import SwiftData
import Testing
@testable import expense

struct MessageParserTests {

    @Test func cardPurchase() throws {
        let text = "Card 420460******7985 used for OMR 3.250 at ROYAL FOOD COURT LLC  on 30/11/2026 17:15:45. Available limit OMR 506.390."
        let message = try #require(MessageParser.parse(text))
        #expect(message.kind == .debit)
        #expect(message.amountMinor == 3250)
        #expect(message.currency == "OMR")
        #expect(message.accountNumber == "420460******7985")
        #expect(message.accountKind == .card)
        #expect(message.merchant == "ROYAL FOOD COURT LLC")
        #expect(message.balanceMinor == 506_390)

        let parts = Calendar.current.dateComponents([.day, .month, .year, .hour, .minute, .second], from: message.date)
        #expect(parts.day == 30 && parts.month == 11 && parts.year == 2026)
        #expect(parts.hour == 17 && parts.minute == 15 && parts.second == 45)
    }

    @Test func foreignCurrencyPurchase() throws {
        let text = "Card 420460******7985 used for USD 100.000 at AMAZON RETAIL  on 27/11/2026 21:34:28. Available limit OMR 726.544."
        let message = try #require(MessageParser.parse(text))
        #expect(message.kind == .debit)
        #expect(message.amountMinor == 100_000)
        #expect(message.currency == "USD")
        #expect(message.merchant == "AMAZON RETAIL")
        #expect(message.balanceMinor == 726_544)
        #expect(message.balanceCurrency == "OMR")
    }

    @Test @MainActor func convertsToHomeCurrency() {
        let rates = ExchangeRates.shared
        #expect(rates.toHome(3250, from: "OMR") == 3250)
        #expect(rates.toHome(100_000, from: "XXX") == nil)
        if rates.text(for: "USD") == ExchangeRates.defaults["USD"] {
            #expect(rates.toHome(100_000, from: "USD") == 38_450)
        }
    }

    @Test func transferBetweenOwnAccounts() throws {
        let text = "OMR 254.000 is debited from your A/C 0319XXXXXXXX0015 and credited to your A/C 0319XXXXXXXX0023 on 29/11/2026 23:29:38."
        let messages = MessageParser.parseAll(text)
        #expect(messages.count == 1)
        let message = try #require(messages.first)
        #expect(message.kind == .transfer)
        #expect(message.amountMinor == 254_000)
        #expect(message.accountNumber == "0319XXXXXXXX0015")
        #expect(message.toAccountNumber == "0319XXXXXXXX0023")
        #expect(message.balanceMinor == nil)
    }

    @Test @MainActor func transferIsNotSpendingOrIncome() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let text = "OMR 254.000 is debited from your A/C 0319XXXXXXXX0015 and credited to your A/C 0319XXXXXXXX0023 on 29/11/2026 23:29:38."
        let outcome = LedgerImporter(context: context).importMessages(MessageParser.parseAll(text), sender: nil)
        #expect(outcome.added == 1)

        let entry = try #require(try context.fetch(FetchDescriptor<LedgerEntry>()).first)
        #expect(entry.kind == .transfer)
        #expect(entry.account?.number == "0319XXXXXXXX0015")
        #expect(entry.toAccount?.number == "0319XXXXXXXX0023")
        #expect(entry.toAccount?.incoming.count == 1)

        let summary = PeriodSummary(entries: [entry], period: .year, interval: Period.year.interval(containing: entry.date))
        #expect(summary.spentMinor == 0)
        #expect(summary.receivedMinor == 0)
    }

    @Test @MainActor func refundReducesSpending() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let text = """
        Card 4XXXXXXXXXXX1234 used for OMR 10.000 at SHOP on 05/12/2026 09:00:00.

        Dear Customer, refund of OMR 4.000 from SHOP has been credited to your card 4XXXXXXXXXXX1234 on 06/12/2026 10:00:00.
        """
        let outcome = LedgerImporter(context: context).importMessages(MessageParser.parseAll(text), sender: nil)
        #expect(outcome.added == 2)

        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let summary = PeriodSummary(entries: entries, period: .year, interval: Period.year.interval(containing: entries[0].date))
        #expect(summary.spentMinor == 6_000)
        #expect(summary.receivedMinor == 0)
        #expect(summary.categorySlices.first?.totalMinor == 6_000)
    }

    @Test @MainActor func averagePerBucketExcludesCurrentPeriod() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let text = """
        Card 4XXXXXXXXXXX1234 used for OMR 10.000 at SHOP on 05/11/2026 09:00:00.

        Card 4XXXXXXXXXXX1234 used for OMR 20.000 at SHOP on 06/11/2026 09:00:00.

        Card 4XXXXXXXXXXX1234 used for OMR 99.000 at SHOP on 02/12/2026 09:00:00.
        """
        _ = LedgerImporter(context: context).importMessages(MessageParser.parseAll(text), sender: nil)
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())

        let calendar = Calendar.current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12)))
        let summary = PeriodSummary(entries: entries, period: .month, interval: Period.month.interval(containing: now))

        // 30 OMR over the 30 days outside December.
        let stats = try #require(summary.averagePerBucket(in: entries, flow: .spent, now: now))
        #expect(stats.periods == 2)
        #expect(stats.value == 1_000)
        #expect(summary.averagePerBucket(in: [], flow: .spent, now: now) == nil)
    }

    @Test func dateLessMessagesUseReceiptTimeAndStayDistinctAcrossDays() throws {
        let text = "Dear Customer, Your a/c no 0319XXXXXXXX0015 has been debited for an amt of OMR 74.430 as payment towards bank muscat Credit Card No. 4204XXXXXXXX7985"
        let monday = Date(timeIntervalSince1970: 1_800_000_000)
        let tuesday = monday.addingTimeInterval(86_400)

        let first = try #require(MessageParser.parse(text, receivedAt: monday))
        let again = try #require(MessageParser.parse(text, receivedAt: monday.addingTimeInterval(60)))
        let next = try #require(MessageParser.parse(text, receivedAt: tuesday))

        #expect(first.date == monday)
        #expect(first.fingerprint == again.fingerprint)
        #expect(first.fingerprint != next.fingerprint)
    }

    @Test @MainActor func senderMatchIsNotReversedContainment() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        context.insert(TrustedSender(name: "BankMuscat"))
        let importer = LedgerImporter(context: context)

        #expect(importer.isAllowed(sender: "AD-BankMuscat-S"))
        #expect(!importer.isAllowed(sender: "Bank"))
        #expect(!importer.isAllowed(sender: "Other"))
    }

    @Test func modelCallReturnsOnTimeoutWithoutWaiting() async {
        let start = ContinuousClock.now
        let result: Int? = await ModelCall.run(timeout: .milliseconds(100)) {
            try? await Task.sleep(for: .seconds(5))
            return 1
        }
        #expect(result == nil)
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    @Test func modelCallReturnsFastResult() async {
        let result = await ModelCall.run(timeout: .seconds(5)) { 42 }
        #expect(result == 42)
    }

    @Test func accountCredit() throws {
        let text = "OMR 1100.000 has been credited to your a/c 0319XXXXXXXX0015 on 29/11/2026 23:17:00. New Available Balance is OMR 1126.069."
        let message = try #require(MessageParser.parse(text))
        #expect(message.kind == .credit)
        #expect(message.amountMinor == 1_100_000)
        #expect(message.accountNumber == "0319XXXXXXXX0015")
        #expect(message.accountKind == .account)
        #expect(message.merchant == nil)
        #expect(message.balanceMinor == 1_126_069)
    }

    @Test func accountDebit() throws {
        let text = "OMR 42.000 is debited from your a/c 0319XXXXXXXX0015 on 26/11/2026 01:44:38. New Available Balance is OMR 26.069."
        let message = try #require(MessageParser.parse(text))
        #expect(message.kind == .debit)
        #expect(message.amountMinor == 42_000)
        #expect(message.balanceMinor == 26_069)
    }

    @Test func receivedViaMobilePayment() throws {
        let text = "Dear Customer, You have received OMR 0.300 from HUSAM HASSAN HUSSAIN AL SHUHAIMI in your a/c 0319XXXXXXXX0015 using Mobile Payment services . Txn Id BMCT016264448248. Avl Bal OMR 871.744."
        let messages = MessageParser.parseAll(text)
        #expect(messages.count == 1)
        let message = try #require(messages.first)
        #expect(message.kind == .credit)
        #expect(message.amountMinor == 300)
        #expect(message.accountNumber == "0319XXXXXXXX0015")
        #expect(message.accountKind == .account)
        #expect(message.balanceMinor == 871_744)
        #expect(message.raw.contains("BMCT016264448248"))
    }

    @Test func multipleMessagesInOrder() {
        let text = """
        Card 420460******7985 used for OMR 3.250 at ROYAL FOOD COURT LLC  on 30/11/2026 17:15:45. Available limit OMR 506.390.
        OMR 1100.000 has been credited to your a/c 0319XXXXXXXX0015 on 29/11/2026 23:17:00. New Available Balance is OMR 1126.069.
        OMR 42.000 is debited from your a/c 0319XXXXXXXX0015 on 26/11/2026 01:44:38. New Available Balance is OMR 26.069.
        """
        let messages = MessageParser.parseAll(text)
        #expect(messages.map(\.amountMinor) == [3250, 1_100_000, 42_000])
        #expect(Set(messages.map(\.fingerprint)).count == 3)
    }

    @Test func ignoresUnrelatedText() {
        #expect(MessageParser.parseAll("Your OTP is 123456. Do not share it.").isEmpty)
    }

    @Test func prettyMerchantName() {
        #expect(Merchant.prettyName("ROYAL FOOD COURT LLC") == "Royal Food Court LLC")
    }

    @Test func creditCardStatement() throws {
        let text = "Your statement for card 420460******7985 has been sent with an outstanding amount of OMR -330.46. The minimum amount of OMR -33.046 is due on 24/12/26"
        let statement = try #require(MessageParser.parseStatements(text).first)
        #expect(statement.cardNumber == "420460******7985")
        #expect(statement.outstandingMinor == 330_460)
        #expect(statement.minimumMinor == 33_046)
        let parts = Calendar.current.dateComponents([.day, .month, .year], from: statement.dueDate)
        #expect(parts.day == 24 && parts.month == 12 && parts.year == 2026)
        #expect(MessageParser.parseAll(text).isEmpty)
    }

    @Test func creditCardPayment() throws {
        let text = "Dear Customer, Your a/c no 0319XXXXXXXX0015 has been debited for an amt of OMR 74.430 as payment towards bank muscat Credit Card No. 4204XXXXXXXX7985"
        let message = try #require(MessageParser.parseAll(text).first)
        #expect(message.kind == .transfer)
        #expect(message.amountMinor == 74_430)
        #expect(message.accountNumber == "0319XXXXXXXX0015")
        #expect(message.toAccountNumber == "4204XXXXXXXX7985")
        #expect(message.toAccountKind == .card)
    }

    @Test @MainActor func cardPaymentMessagesMergeIntoOneEntry() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let importer = LedgerImporter(context: context)
        let debit = "Dear Customer, Your a/c no 0319XXXXXXXX0015 has been debited for an amt of OMR 142.000 as payment towards bank muscat Credit Card No. 4204XXXXXXXX7985"
        let receipt = "Payment of OMR 142.000 has been credited on your card 420460******7985 on \(Self.dayText(.now)) 16:21:57"

        let parsedReceipt = try #require(MessageParser.parseAll(receipt).first)
        #expect(parsedReceipt.isCardPayment)
        #expect(parsedReceipt.accountNumber.isEmpty)
        #expect(parsedReceipt.amountMinor == 142_000)

        importer.importMessages(MessageParser.parseAll(debit), sender: nil)
        importer.importMessages(MessageParser.parseAll(receipt), sender: nil)
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(entries.count == 1)
        #expect(entries.first?.account?.number == "0319XXXXXXXX0015")
        #expect(try context.fetch(FetchDescriptor<BankAccount>()).filter { $0.kind == .card }.count == 1)

        let otherContainer = try ModelContainer(for: LedgerStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let other = otherContainer.mainContext
        let reverse = LedgerImporter(context: other)
        reverse.importMessages(MessageParser.parseAll(receipt), sender: nil)
        reverse.importMessages(MessageParser.parseAll(debit), sender: nil)
        let merged = try other.fetch(FetchDescriptor<LedgerEntry>())
        #expect(merged.count == 1)
        #expect(merged.first?.account?.number == "0319XXXXXXXX0015")
    }

    private static func dayText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd/MM/yyyy"
        return f.string(from: date)
    }

    @Test @MainActor func paymentSettlesStatementOnSameCard() throws {
        let container = try ModelContainer(
            for: LedgerStore.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let importer = LedgerImporter(context: context)
        let due = Calendar.current.date(byAdding: .day, value: 5, to: .now)!
        let statement = ParsedStatement(
            cardNumber: "420460******7985", currency: "OMR",
            outstandingMinor: 330_460, minimumMinor: 33_046, dueDate: due, raw: "statement"
        )
        let first = importer.importMessages([], statements: [statement], sender: nil)
        #expect(first.statementsAdded == 1 && first.reminders.count == 1)

        let payment = "Your a/c no 0319XXXXXXXX0015 has been debited for an amt of OMR 74.430 as payment towards bank muscat Credit Card No. 4204XXXXXXXX7985"
        let second = importer.importMessages(MessageParser.parseAll(payment), sender: nil)
        #expect(second.paidReminderIDs.count == 1)
        #expect(try context.fetch(FetchDescriptor<BankAccount>()).filter { $0.kind == .card }.count == 1)
        let saved = try #require(try context.fetch(FetchDescriptor<CardStatement>()).first)
        #expect(saved.paidAt != nil)
        #expect(!saved.showsReminder)
    }
}

struct CardNetworkTests {
    @Test func detectsNetworks() {
        #expect(CardNetwork.detect(from: "420460******7985") == .visa)
        #expect(CardNetwork.detect(from: "5412 75** **** 1234") == .mastercard)
        #expect(CardNetwork.detect(from: "222100******1234") == .mastercard)
        #expect(CardNetwork.detect(from: "371449*****1234") == .amex)
        #expect(CardNetwork.detect(from: "601100******1234") == .discover)
        #expect(CardNetwork.detect(from: "352800******1234") == .jcb)
        #expect(CardNetwork.detect(from: "622126******1234") == .unionPay)
        #expect(CardNetwork.detect(from: "675900******1234") == .maestro)
    }

    @Test func unknownOrMasked() {
        #expect(CardNetwork.detect(from: "0319XXXXXXXX0015") == nil)
        #expect(CardNetwork.detect(from: "******7985") == nil)
        #expect(CardNetwork.detect(from: "") == nil)
    }

    @Test func accountsHaveNoNetwork() {
        #expect(BankAccount(number: "420460******7985", kind: .card).network == .visa)
        #expect(BankAccount(number: "420460******7985", kind: .account).network == nil)
    }
}

struct ExtractionGuardTests {
    private let text = "a payment of OMR 12.500 at SHOP. Balance: OMR 1,300.250."

    @Test func keepsNumbersWrittenInTheMessage() {
        #expect(MessageExtractor.verifiedNumber("12.500", in: text) == "12.500")
        #expect(MessageExtractor.verifiedNumber("1,300.250", in: text) == "1300.250")
    }

    @Test func repairsDroppedDecimalPoint() {
        #expect(MessageExtractor.verifiedNumber("12500", in: text) == "12.500")
        #expect(MessageExtractor.verifiedNumber("1300250", in: text) == "1300.250")
    }

    @Test func rejectsNumbersNotInTheMessage() {
        #expect(MessageExtractor.verifiedNumber("99.000", in: text) == nil)
        #expect(MessageExtractor.verifiedNumber("", in: text) == nil)
    }
}

@Suite(.enabled(if: MessageExtractor.isAvailable, "Apple Intelligence is not available"))
struct AIExtractionTests {

    private static let unknownDebit = "Dear Customer, a payment of OMR 12.500 was made at CARREFOUR MAWALEH from your account 0319XXXXXXXX0015 on 01/12/2026 14:05:10. Balance: OMR 300.250."

    @Test func regexDoesNotReadUnknownTemplate() {
        #expect(MessageParser.parseAll(Self.unknownDebit).isEmpty)
    }

    @Test func readsUnknownTemplate() async throws {
        let messages = await MessageExtractor.aiFallback(for: Self.unknownDebit)
        let message = try #require(messages.first)
        #expect(messages.count == 1)
        #expect(message.kind == .debit)
        #expect(message.amountMinor == 12_500)
        #expect(message.currency == "OMR")
        #expect(message.accountNumber.hasSuffix("0015"))
        #expect(message.balanceMinor == 300_250)
    }

    @Test func readsUnknownCredit() async throws {
        let text = "Your account 0319XXXXXXXX0015 has been topped up with OMR 50.000 by salary transfer. Current balance OMR 400.000."
        let message = try #require(await MessageExtractor.aiFallback(for: text).first)
        #expect(message.kind == .credit)
        #expect(message.amountMinor == 50_000)
        #expect(message.merchant == nil)
    }

    @Test func ignoresOneTimePasscode() async {
        let messages = await MessageExtractor.aiFallback(for: "Your OTP is 482913. Do not share it with anyone. It expires in 5 minutes.")
        #expect(messages.isEmpty)
    }

    @Test func skipsMessagesTheRegexAlreadyReads() async {
        let known = "OMR 42.000 is debited from your a/c 0319XXXXXXXX0015 on 26/11/2026 01:44:38. New Available Balance is OMR 26.069."
        #expect(await MessageExtractor.aiFallback(for: known).isEmpty)
    }

    @Test func fingerprintIsStableForSameMessage() async throws {
        let first = try #require(await MessageExtractor.aiFallback(for: Self.unknownDebit).first)
        let second = try #require(await MessageExtractor.aiFallback(for: Self.unknownDebit).first)
        #expect(first.fingerprint == second.fingerprint)
    }
}
