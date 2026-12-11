# Plan 004: Make deleting a transaction recoverable

> **Executor instructions**: Follow step by step; verify each; STOP on any STOP condition. Update `plans/README.md` when done.
>
> **Drift check**: written against `a9a84c6` plus working-tree edits; compare excerpts to live code; mismatch = STOP.

## Status
- **Priority**: P1  **Effort**: S  **Risk**: MED (data)  **Depends on**: none  **Category**: bug/UX
- **Planned at**: `a9a84c6` + working tree, 2026-12-12

## Why this matters
Swipe-to-delete on an Activity row calls `context.delete` immediately. An accidental swipe silently destroys a ledger entry (data is on-device only, no cloud copy). Re-import dedupes by `fingerprint`, so the user may not be able to recover it from the original SMS either.

## Current state
`ActivityView.swift`, `transactionList`:
```swift
.onDelete { offsets in
    for index in offsets { context.delete(section.entries[index]) }
}
```
Model: `LedgerEntry` (SwiftData, `Models/Models.swift`) with `@Attribute(.unique)` `fingerprint`, relationships `merchant`, `account`, `categoryOverride`. Undo infrastructure: check `ModelContext.undoManager` (not enabled by default) — do not assume an app-level undo helper exists.

## Commands you will need
Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project expense.xcodeproj -scheme expense -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E "error:|BUILD"`
Tests: `... test` (Swift Testing; only `MessageParser` covered).

## Scope
**In scope**: `expense/Views/Activity/ActivityView.swift`; optionally one new small file `expense/Views/Design/UndoToast.swift`.
**Out of scope**: model schema, `LedgerImporter`, other delete sites (Settings, Plan).

## Steps
### Step 1: Replace `.onDelete` with a trailing swipe action that confirms
Use `.swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = entry } }` on each row, and a `.confirmationDialog("Delete this transaction?", isPresented:..., presenting: pendingDelete)` with a destructive "Delete" and Cancel. Add `@State private var pendingDelete: LedgerEntry?`.
**Verify**: build; in app, swipe → Delete → dialog appears; Cancel keeps the row.

### Step 2 (optional, only if time): add undo
After confirming, instead of deleting immediately show a bottom toast "Transaction deleted · Undo" for ~5 s and delete when it expires or the user leaves; Undo cancels. Keep it in one small view modifier. If this grows past ~60 lines, SKIP and keep Step 1 only.
**Verify**: build; delete then tap Undo restores the row.

## Test plan
Manual: delete with confirm, cancel, delete another; entries count in Overview total changes accordingly.

## Done criteria
- [ ] Build succeeds
- [ ] `grep -n "onDelete" expense/Views/Activity/ActivityView.swift` shows no unguarded delete in `transactionList`
- [ ] Swipe-delete requires confirmation; Cancel leaves data intact

## STOP conditions
- SwiftData `context.delete` semantics differ (e.g. delete rules cascade unexpectedly): STOP, report.
- Need to change the model to support soft delete: STOP, that is a separate plan.

## Maintenance notes
A soft-delete flag (`isDeleted`/`deletedAt`) would give true undo and trash but changes the schema and importer; deferred.
