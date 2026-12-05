# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
An individual in Oman tracking personal spending passively. They glance at the app to see where money went; they rarely enter data by hand.

## Product Purpose
Records expenses automatically from bank SMS text and turns them into a ledger of transactions, accounts, and places (merchants). Success: the ledger stays accurate with no manual entry.

## Positioning
Zero manual entry. iOS can't read Messages, so a Shortcuts personal automation passes each bank SMS to the app (`LogBankMessageIntent`), where it is parsed on-device. No accounts, no cloud, no third-party SDKs.

## Operating Context
- Shortcuts automation → `LogBankMessageIntent` → `MessageParser` → `LedgerImporter` → SwiftData → SwiftUI.
- Five tabs: Overview, Activity, Places, Plan (goals, budgets, income vs expenses, insights), Settings; onboarding gated by `didOnboard`.
- New merchants trigger a local notification that opens a place sheet to categorise them.

## Capabilities and Constraints
- Currency is OMR only for now; money is integer thousandths (3 decimals), displayed via `Money.format`.
- Parses card purchase, account credit, and account debit SMS formats; dedupes by message fingerprint; optional trusted-sender filter.
- Category is `categoryOverride ?? merchant.category`.
- Data stays on device. Deployment target iOS 26.0.
- Undecided: App Store distribution vs personal use; Arabic/RTL support.

## Evidence on Hand
Demo data via the `-seedDemo` launch argument. No real user testimonials or metrics exist; do not fabricate any.

## Product Principles
- Capture should be invisible; the app earns attention only when there is something to review.
- Money is exact: never approximate or float.
- Privacy by construction: everything stays on the device.
- Ask the user only when the data can't decide (e.g. a new merchant's category).
