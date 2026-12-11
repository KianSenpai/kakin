# Plan 007: Polish Activity rows (truncation, day totals)

> **Executor instructions**: Follow step by step; verify each; STOP on any STOP condition. Update `plans/README.md` when done.
>
> **Drift check**: written against `a9a84c6`; compare the excerpt to the live `EntryRow` in `expense/Views/Design/Components.swift`; mismatch = STOP.

## Status
- **Priority**: P3  **Effort**: S  **Risk**: LOW  **Depends on**: none  **Category**: UX
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Merchant names truncate hard ("Lulu Hypermark…") because the amount is `.fixedSize()` and the title is `lineLimit(1)`; users can't tell which Lulu branch. Day headers show only the spend total, which is unlabeled ("OMR 293.050") and ignores income.

## Current state
`Components.swift` `EntryRow`:
```swift
Text(entry.title).font(.body.weight(.medium)).foregroundStyle(Theme.ink).lineLimit(1)
Text(subtitle).font(.caption)...lineLimit(1)
...
Text(entry.signedAmountText).font(.body.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize()
```
`ActivityView` day header: `HStack { Text(section.title); Spacer(); if section.spentMinor > 0 { Text(Money.format(...)).monospacedDigit() } }`. `EntryRow` is also used in `PlaceDetailView`, `EntriesListView` (`showsDate: true`).
Convention: Dynamic Type text styles, `Theme` colors, money via `Money.format`.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"`

## Scope
**In scope**: `expense/Views/Design/Components.swift` (EntryRow only), `expense/Views/Activity/ActivityView.swift` (day header only)
**Out of scope**: glyph design, other Components, `DaySection` logic.

## Steps
### Step 1: Allow two-line titles
Change title to `.lineLimit(2)` with `.minimumScaleFactor(1)` and keep subtitle one line. Keep `.fixedSize()` on the amount.
**Verify**: build; with demo data "Lulu Hypermarket …" shows its full name on two lines; rows without long names unchanged height.

### Step 2: Label the day total
In the header, change the total to `Text("\(Money.format(...)) spent")` (small, `.caption` weight). Do not change grouping or add income.
**Verify**: build; header reads "OMR 293.050 spent".

### Step 3: Check Dynamic Type
Simulator: set larger text (`xcrun simctl ui booted content_size accessibility-large`) and confirm rows do not clip.

## Test plan
Manual screenshots at default and accessibility-large sizes; also check `PlaceDetailView` rows.

## Done criteria
- [ ] Build succeeds
- [ ] Long names wrap to two lines; amounts never wrap or clip
- [ ] Only the two in-scope files modified

## STOP conditions
- `EntryRow` has diverged from the excerpt.
- Two-line titles break `PlaceDetailView` layout in a way needing larger redesign.

## Maintenance notes
Deferred: showing net (income − spend) per day; needs a product decision.
