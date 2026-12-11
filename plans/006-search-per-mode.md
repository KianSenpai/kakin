# Plan 006: Keep search text separate per Activity mode

> **Executor instructions**: Follow step by step; verify each; STOP on any STOP condition. Update `plans/README.md` when done.
>
> **Drift check**: written against `a9a84c6` plus working-tree edits to `ActivityView.swift`; compare excerpts to live code; mismatch = STOP.

## Status
- **Priority**: P3  **Effort**: S  **Risk**: LOW  **Depends on**: none  **Category**: UX
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Activity has one `search` string shared by Transactions and Places. Typing "talabat" in Transactions then switching to Places silently filters places by the same text (and vice versa), which looks like missing data.

## Current state
`ActivityView.swift`:
```swift
@State private var mode: ActivityMode = .transactions
@State private var search = ""
...
.searchable(text: $search, prompt: mode == .transactions ? "Places, categories, accounts" : "Search places")
...
case .places: PlacesView(search: search)
```
`filtered` (transactions) reads `search`. `PlacesView(search:)` takes a plain `String`.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"`

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`
**Out of scope**: `PlacesView.swift`.

## Steps
### Step 1: Two search states
Replace `search` with `transactionSearch` and `placeSearch`. Add `private var searchBinding: Binding<String> { mode == .transactions ? $transactionSearch : $placeSearch }`; use it in `.searchable(text: searchBinding, ...)`. `filtered` and the empty-state overlay use `transactionSearch`; `PlacesView(search: placeSearch)`.
**Verify**: build succeeds; `grep -n "\bsearch\b" ActivityView.swift` shows no stale single `search` use.

### Step 2: Manual check
Type in Transactions, switch to Places: field is empty; switch back: original text restored.

## Test plan
Manual only.

## Done criteria
- [ ] Build succeeds
- [ ] Search text is independent per mode
- [ ] Only `ActivityView.swift` modified

## STOP conditions
- `.searchable` loses focus/dismisses on binding swap in a way that can't be avoided: report and propose `.id(mode)` on the searchable container instead.

## Maintenance notes
If `mode` becomes persisted (`@SceneStorage`), persist the two strings the same way.
