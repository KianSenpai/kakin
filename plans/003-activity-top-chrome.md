# Plan 003: Reduce stacked chrome at the top of Activity

> **Executor instructions**: Follow step by step; verify each; STOP on any STOP condition. Update `plans/README.md` when done.
>
> **Drift check**: written against `a9a84c6` plus uncommitted working-tree edits to `ActivityView.swift`. Compare excerpts to live code; mismatch = STOP.

## Status
- **Priority**: P2  **Effort**: S  **Risk**: LOW  **Depends on**: 002  **Category**: direction (UX)
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
On iPhone 17 the first transaction starts about a third of the way down: nav title, search field, Transactions|Places segmented control, then the category chip row. The page's purpose (scan recent spending) is pushed below the fold. Plan 002 removes the chip row; this plan trims the rest.

## Current state
`ActivityView.body` (working tree):
```swift
NavigationStack {
    Group { switch mode { case .transactions: transactionList; case .places: PlacesView(search: search) } }
    .navigationTitle("Activity")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaBar(edge: .top) { modePicker }
    .searchable(text: $search, prompt: ...)
    .toolbar { ... }
}
```
`modePicker` is a segmented `Picker` with `.padding(.horizontal)` and `.padding(.bottom, 8)`. Note: `safeAreaInset` + large titles broke layout (blank title area, hidden search) — keep `.inline` and `safeAreaBar`.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"`
Screenshot: `xcrun simctl io booted screenshot /tmp/activity.png` after `xcrun simctl launch --terminate-running-process booted kian.expense -seedDemo`.

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`
**Out of scope**: `PlacesView`, tab structure in `ContentView.swift`.

## Steps
### Step 1: Hide search until needed
Use `.searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: ...)` so it tucks away on scroll, and/or `.searchToolbarBehavior(.minimize)` (iOS 26) so search collapses to a toolbar button. Choose `.minimize` if it compiles on the deployment target (iOS 26.0).
**Verify**: build; screenshot shows no full-width search bar at rest.

### Step 2: Tighten the mode picker
Keep `modePicker` but remove extra vertical padding to 4pt top/8pt bottom; keep full-width segmented control (44pt hit area).
**Verify**: screenshot — first transaction row (day header) begins within the top ~25% of the screen.

## Test plan
Manual only: screenshots in light and dark (`xcrun simctl ui booted appearance dark`), plus Places mode, confirming the search affordance still reachable.

## Done criteria
- [ ] Build succeeds
- [ ] Screenshot: search not occupying a full row at rest; picker intact
- [ ] Search still filters in both modes
- [ ] Only `ActivityView.swift` modified

## STOP conditions
- `.searchToolbarBehavior` unavailable and drawer `.automatic` leaves the layout broken.
- Anything requires a custom nav bar (reinventing system navigation is out of bounds).

## Maintenance notes
Reviewer: verify large Dynamic Type; the segmented labels must not truncate.
