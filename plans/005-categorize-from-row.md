# Plan 005: Categorize a transaction directly from its Activity row

> **Executor instructions**: Follow step by step; verify each; STOP on any STOP condition. Update `plans/README.md` when done.
>
> **Drift check**: written against `a9a84c6` plus working-tree edits; compare excerpts to live code; mismatch = STOP.

## Status
- **Priority**: P2  **Effort**: M  **Risk**: LOW  **Depends on**: none  **Category**: direction (UX)
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Uncategorized debits (e.g. "Account debit" OMR 280.000) show a grey "?" glyph. The product promise is "zero manual entry"; the one manual job left is categorizing. Today the user must open the entry detail sheet, find the picker, and return. A swipe/context action makes the common job a two-tap task.

## Current state
- `LedgerEntry` (`Models/Models.swift`): `var merchant: Merchant?`, `var categoryOverride: SpendCategory?`, computed `var category: SpendCategory? { categoryOverride ?? merchant?.category }`.
- `EntryRow` and `EntryGlyph` in `expense/Views/Design/Components.swift` (`EntryRow` at ~line 137, takes `entry`, `showsDate`).
- `CategoryMenu` (Components.swift:115) edits a *merchant's* category (`$merchant.category`); applies to all past/future purchases there.
- Activity rows are `Button { selected = entry } label: { EntryRow(entry: entry) }` in `ActivityView.transactionList`, with `@Query categories: [SpendCategory]` already available.
- Domain rule: place category applies to all purchases at that place; per-entry change uses `categoryOverride`.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"`

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`
**Out of scope**: model, `Components.swift` visuals, `EntryDetailView`.

## Steps
### Step 1: Add a leading swipe action "Categorize"
On each row: `.swipeActions(edge: .leading) { Menu / or buttons per category }`. Prefer a `.contextMenu` with a `Menu("Category", systemImage: "tag")` containing a `Picker` over `categories` that sets: if `entry.merchant != nil` → `entry.merchant?.category = value` (matches the app's "category applies to place" rule); else `entry.categoryOverride = value`.
**Verify**: build; long-press an uncategorized row → pick Food → glyph/tint updates immediately.

### Step 2: Surface it for uncategorized rows only
When `entry.category == nil && entry.kind == .debit`, also show a small trailing "Categorize" prompt in the row subtitle area? NO — keep rows clean; rely on context menu + leading swipe. Add `.accessibilityAction(named: "Categorize")` equivalents.
**Verify**: VoiceOver actions list contains Categorize (inspect via code review).

## Test plan
Manual with `-seedDemo`: categorize "Account debit" row; check Overview category totals update.

## Done criteria
- [ ] Build succeeds
- [ ] Context menu and swipe set category correctly for merchant-backed and merchant-less entries
- [ ] Only `ActivityView.swift` modified

## STOP conditions
- Setting `merchant.category` from the row alters unrelated entries unexpectedly beyond the documented place rule — report instead of guessing.
- `entry.merchant` is nil for most uncategorized debits (then use `categoryOverride` only and note it).

## Maintenance notes
Consider a confirmation note "Applies to all purchases at <place>" when changing a merchant category.
