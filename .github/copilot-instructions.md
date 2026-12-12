# Copilot instructions

SwiftUI + SwiftData iOS app (deployment target iOS 26.0, Swift 5 mode) that records expenses from bank SMS text. Third-party UI packages: BorderBeamKit and ThinkingOrbsKit; `SwiftPieces` is vendored.

## Build & test

Requires full Xcode (the active developer dir may be Command Line Tools; use `sudo xcode-select -s /Applications/Xcode.app` or `DEVELOPER_DIR`). Scheme: `expense`.

```sh
xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild ... test                                         # all tests
xcodebuild ... test -only-testing:expenseTests/MessageParserTests/cardPurchase   # single test
```

- Unit tests use Swift Testing (`import Testing`, `@Test`, `#expect`), not XCTest. They live in `expenseTests/` and cover `MessageParser`.
- No linter is configured.
- Launch the app with the `-seedDemo` argument to populate demo data (`DemoData.seed`) and mark the shortcut as connected.

## Architecture

Data flow: **Shortcuts automation → `LogBankMessageIntent` → `MessageParser` → `LedgerImporter` → SwiftData → SwiftUI views**.

- iOS can't read Messages, so a Shortcuts personal automation runs `LogBankMessageIntent` (`Intents/`) with the SMS text and sender. The intent runs outside the UI, so it uses `LedgerStore.container.mainContext` directly. The app and intent share this one on-disk container (`Application Support/Expense.store`).
- `MessageParser` (`Models/`) regex-parses bank SMS formats (card purchase, account credit, account debit) into `ParsedMessage`. New SMS formats mean a new regex plus a test in `expenseTests`.
- `LedgerImporter` (in `LedgerStore.swift`) dedupes by `fingerprint` (normalised message text, `@Attribute(.unique)` on `LedgerEntry`), filters by `TrustedSender` (an empty list allows everyone), and finds or creates `BankAccount` and `Merchant`. New merchants trigger a local notification (`PlaceNotifier`); tapping it sets `PlacePrompt.shared.merchantKey`, which `ContentView` observes to open the place sheet.
- Schema is listed in `LedgerStore.schema`; add every new `@Model` there. Models are in `Models/Models.swift`.
- A transaction's category is `categoryOverride ?? merchant.category`.
- `ContentView` is a 4-tab `TabView` (Overview, Activity, Places, Settings) plus an onboarding full-screen cover gated by `@AppStorage("didOnboard")`. Views are in `Views/`; styling comes from `Theme` (brand tint, rounded font design).
- `LedgerStore.preview` is an in-memory seeded container; use it in `#Preview`s.

## Conventions

- Money is stored as integer minor units in thousandths (OMR has 3 decimals: `3.250` → `3250`). Use `Money.format` for display, never floating point.
- Types touched from the intent, notification delegate, or parser are marked `nonisolated` (and `Sendable` where relevant); UI/model-context work stays on `@MainActor`.
- Merchant identity is `Merchant.key(for:)`; the display name comes from `Merchant.prettyName`.
- Files carry the Xcode header comment (`//  File.swift` / `//  expense`).
