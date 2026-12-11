# MERGE_NOTES: BudgetVibeCard

Step 0 inspection. No source changes yet.

## Protected (read-only) — "My cards"
- `expense/Views/Overview/SummaryView.swift`: `CardsRow` (section, line ~577) and its helpers. It lives in the same file as the vibe card and the Budget card call site, so edits to that file must not touch `CardsRow`.
- `AccountCardView`, card gradient view and card styles (find with `grep AccountCardView`). Fork, never edit.

## Budget card (today)
- `expense/Views/BudgetBurn/BudgetBurnCard.swift`: `BudgetBurnCard` (data wrapper) + `BudgetBurnCardBody` (pure view).
- Inputs: `@Query entries`, `@Query budgets`; `Budget.overallLimit(in:)` (overall budget only, `category == nil`); month `PeriodSummary`; `BudgetStatus.cycleInputs`, `.evaluate`, `.remainingPerDay`.
- Renders nothing when there is no overall budget (not a "set a budget" state).
- Children: `BudgetBurnView` (scene), `FlameField`, `SmokeEmitter`, `EmberEmitter`; shared `Shared/BudgetScenery.swift`, `Shared/BudgetSceneStatic.swift` (also used by `ExpenseWidgets/BudgetWidget.swift`).
- Composed in: `SummaryView.swift:55`, inside the first column after `AIInsightCard`. Not a carousel; single card.
- Tap: none. No navigation, no actions.
- Persisted state: none. Hysteresis `held` is `@State` (lost on relaunch).
- Preview: two in `BudgetBurnCard.swift`.
- Tests: `expenseTests/BudgetStatusTests.swift`.

## Spending vibe card (today)
- `AIInsightCard` in `SummaryView.swift` (~line 470–560). Title "Spending vibes".
- Inputs: all `entries` (unscoped by account, period or budget); currency `ExchangeRates.home`.
- Pipeline: `RoastEntry` -> `RoastFactBuilder.candidates` -> `RoastPicker.pick(recent: RoastHistory.recent())` -> `RoastWriter.roast` (LanguageModelSession, 2 attempts, 20 s timeout, `validate`, deterministic `fallback`).
- Visible only if `SystemLanguageModel` available and debit count >= `RoastThresholds().minTransactions`. No sensitivity gate beyond category exclusion (`CategoriesView` "never appears in Spending vibes").
- Tap: none. Refresh button only.
- Persisted: `@AppStorage aiInsightText`, `aiInsightStamp` (stamp = debit count + day); `UserDefaults roastRecentAngles` (last 4 angles).
- Tests: `expenseTests/RoastTests.swift` (facts, picker, validate, fallback, prompt).
- Analytics events: none exist in the repo.

## Mismatches between spec and repo (need decisions)
1. BudgetState thresholds today: calm <1.0, alert 1.0–1.2, danger 1.2–1.5, lifeSupport >1.5 (upper 2.2), hysteresis 0.03. Spec: 0.90 / 1.10 / 1.40, lifeSupport upper 2.0. `Shared/BudgetStatus.swift` is shared with the widget.
2. Remaining per day: repo uses `(limit - spent) / max(1, days - day + 1)` (matches spec; integer minor-unit division, can be negative). Spec ratio uses `spent * days / (budget * day)` (equivalent).
3. Budget scope: repo supports only the overall budget on the card; category budgets exist in `Budget` but are not shown. No carousel, no "no budget" state, no "details" destination.
4. `./svg` contents vs spec (see below).
5. No analytics layer; "analytics events" in the spec have nothing to migrate.
6. Pipeline: `RoastWriter.instructions` is unchanged by plan. `examples(currency:)` and `prompt(for:currency:)` must change (spec replaces generic examples with a per-mood one).

## ./svg assets
Present (18): acc_bandage, acc_bowtie, acc_halo, acc_hardhat, acc_monocle, acc_tophat, bubble, cat_alert, cat_calm, cat_danger, cat_lifesupport, ecg_monitor, ember, flame, flame_tall, iv_drip, smoke_puff, smoke_puff_dark.

Missing from spec:
- Cats: cat_smug, cat_sleepy, cat_bored, cat_suspicious, cat_sassy, cat_shocked, cat_cursed, cat_dead, cat_thinking.
- Accessories: acc_talk, acc_shades, acc_nightcap, acc_zzz.
- Old cat_alert/calm/danger/lifesupport are not in the spec.

Already in `Assets.xcassets` (old scene): bubble, ecg_monitor, ember, flame*, iv_drip, smoke_puff, face_*, pig_base, etc.

## Planned file changes (provisional)
- Add: `BudgetVibeCard`, `BudgetVibeViewModel`, `CatMood`, `CatPreset`, `TypingSchedule`, `TypewriterText`, `SpeechBubbleShape`, new tests.
- Merge/edit: `BudgetBurnCard.swift` -> container reused; `RoastWriter.swift` (additive mood params); `SummaryView.swift` (call sites only, remove `AIInsightCard` last); `BudgetStatus.swift` (thresholds, only if approved).
- Delete (final commit): `AIInsightCard`, `BudgetBurnCardBody` pig/room scene remnants, old previews, dead assets.
