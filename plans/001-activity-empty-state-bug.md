# Plan 001: Show a correct empty state when Activity filters match nothing

> **Executor instructions**: Follow step by step; run every verification and confirm the expected result before moving on. On any STOP condition, stop and report. Update this plan's row in `plans/README.md` when done.
>
> **Drift check (run first)**: the plans were written against commit `a9a84c6` PLUS uncommitted working-tree edits (Activity now has a `mode` Transactions/Places picker). Compare the "Current state" excerpts to the live file; on mismatch, STOP.

## Status
- **Priority**: P1  **Effort**: S  **Risk**: LOW  **Depends on**: none  **Category**: bug
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Filtering Activity by a category/type/account that has no entries shows "No Results for ''" because the overlay always uses `ContentUnavailableView.search(text: search)` even when `search` is empty. Users see a broken-looking empty state and no way out.

## Current state
`expense/Views/Activity/ActivityView.swift`, in `transactionList`:
```swift
.overlay {
    if entries.isEmpty {
        ContentUnavailableView { Label("No transactions", systemImage: "list.bullet.rectangle") } actions: { Button("Paste messages") { showImport = true } }
    } else if filtered.isEmpty {
        ContentUnavailableView.search(text: search)
    }
}
```
State vars: `search`, `kind: KindFilter`, `account: BankAccount?`, `category: SpendCategory?`.
Conventions: SwiftUI, Swift Testing for unit tests (none needed for views), motion via `motion.perform(Motion.snappy)`.

## Commands you will need
| Purpose | Command | Expected |
|---|---|---|
| Build | `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 \| grep -E "error:\|BUILD"` | `** BUILD SUCCEEDED **` |

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`
**Out of scope**: `PlacesView.swift`, `EntryRow`, the Filter menu layout (plan 002 changes it).

## Steps
### Step 1: Add a `hasActiveFilters` computed property
In `ActivityView`: `private var hasActiveFilters: Bool { kind != .all || account != nil || category != nil }`.
**Verify**: build succeeds.

### Step 2: Replace the `filtered.isEmpty` branch
- If `!search.isEmpty` keep `ContentUnavailableView.search(text: search)`.
- Else (filters only): `ContentUnavailableView { Label("No matching transactions", systemImage: "line.3.horizontal.decrease.circle") } description: { Text("Nothing fits the current filters.") } actions: { Button("Clear filters") { motion.perform(Motion.snappy) { kind = .all; account = nil; category = nil } } }`.
**Verify**: build succeeds.

### Step 3: Manual check
Run the app with `-seedDemo`, open Activity, pick a Filter → Type → Transfers (or any combination with no data). Expect the new empty state and "Clear filters" restoring the list.

## Test plan
No unit test (pure view). Manual check in Step 3 only.

## Done criteria
- [ ] Build succeeds
- [ ] Empty filter result shows "No matching transactions" with working Clear filters button
- [ ] Typing a search with no hits still shows the system search empty state
- [ ] Only `ActivityView.swift` modified

## STOP conditions
- `transactionList` no longer exists or the overlay differs from the excerpt.
- Fix needs changes outside the in-scope file.

## Maintenance notes
Plan 002 moves filters into one place; keep `hasActiveFilters` reusable there (it will also drive a Clear affordance).
