# Plan 002: Unify Activity filters into one visible, clearable model

> **Executor instructions**: Follow step by step; verify each step; STOP on any STOP condition. Update `plans/README.md` status when done.
>
> **Drift check**: written against `a9a84c6` plus uncommitted working-tree edits to `expense/Views/Activity/ActivityView.swift`. Compare excerpts to the live file; mismatch = STOP.

## Status
- **Priority**: P1  **Effort**: M  **Risk**: LOW  **Depends on**: 001  **Category**: direction (UX)
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Filtering is split: Type and Account live in a toolbar Filter menu, Category in a chip row on the page. Nothing summarises what is active or offers one-tap Clear. Users forget a filter is on and think entries are missing.

## Current state
`ActivityView.swift`:
- State: `kind: KindFilter` (`.all/.spent/.received/.transfers`), `account: BankAccount?`, `category: SpendCategory?`.
- `categoryChips` is a horizontal `ScrollView` of `chip(...)` buttons, placed as the first row of `transactionList`'s `List` when `!categories.isEmpty`.
- Toolbar (`.transactions` case) has a `Menu("Filter", systemImage: ...)` containing `Picker("Type", selection: $kind)` and `Picker("Account", selection: $account)`; its icon switches to `.fill` variant when any filter is active.
- `chip(_:tint:selected:action:)` is the existing chip builder (44pt min height, `motion.perform(Motion.snappy)`).
Conventions: `Theme.brand/ink/muted/tile`, `TouchTarget.minimum`, `.buttonStyle(.pressable)`.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"` → `** BUILD SUCCEEDED **`

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`
**Out of scope**: `PlacesView.swift`, `Components.swift`, data model, `KindFilter` cases.

## Steps
### Step 1: Move the Category filter into the Filter menu
Add a third `Picker("Category", selection: $category)` (tags `SpendCategory?`, with "All categories" for `nil`, each item a `Label(name, systemImage: symbol)`) to the Filter menu. Add `Button("Clear filters", role: .destructive)` visible only when `hasActiveFilters` (from plan 001) that resets all three.
**Verify**: build succeeds.

### Step 2: Replace the category chip row with an active-filter summary
Remove `categoryChips` usage. When `hasActiveFilters`, show a single first `List` row (same `listRowInsets(EdgeInsets())` / clear background as the old chips) with a horizontal scroll of removable pills (e.g. "Food ✕", "Spent ✕", "Salary account ✕"), each tapping to clear just that filter, using `chip`-style 44pt targets. When no filters are active, show nothing (reclaims ~70pt of vertical space).
**Verify**: build; run app with `-seedDemo`; no chip row with filters off; selecting Category → Food shows one "Food ✕" pill; tapping it clears.

### Step 3: Accessibility
Each pill: `.accessibilityLabel("Remove filter \(title)")`. Filter menu button: `.accessibilityValue(hasActiveFilters ? "Filters active" : "No filters")`.
**Verify**: build succeeds.

## Test plan
No unit tests (view-only). Manual: with demo data apply each of Type, Account, Category alone and combined; confirm pills match, ✕ and Clear work, empty-state from plan 001 appears for impossible combos.

## Done criteria
- [ ] Build succeeds
- [ ] `grep -n "categoryChips" expense/Views/Activity/ActivityView.swift` returns no matches (or only an unused-free definition removed)
- [ ] Category selectable from the Filter menu; pills reflect active filters
- [ ] Only `ActivityView.swift` modified

## STOP conditions
- Filter state variables or menu are structured differently from the excerpt.
- `SpendCategory`/`BankAccount` aren't `Hashable` for Picker tags (existing code already tags them, so this should hold; if not, STOP).

## Maintenance notes
If more filters (date range, amount) are added, extend the same pills model. Reviewer: check Dynamic Type — pills scroll horizontally, don't wrap.
