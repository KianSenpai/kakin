# UI audit

Scope: SwiftUI app, deployment target iOS 26.0, Swift 5 mode. No UIKit hosting islands; one UIKit wrapper (`ShareFileSheet`, `UIActivityViewController`). Rank = impact × effort.

## Protected: "My Card" (read-only)

| File | Why |
|---|---|
| `expense/Views/Overview/SummaryView.swift` | Defines `CardsRow` and `AccountCardView` ("My cards" section) and composes them into Overview. |
| `expense/Views/Design/CardArt.swift` | Defines `CardArt` (card artwork) and `NetworkMark`. |

Shared symbols the card uses: `Theme.*` colors, `Theme.softShadow`, `Money`. These keep their values. New elevation/radius tokens are forks, so the card stays on the originals.

Consequence: everything else inside `SummaryView.swift` (Overview header, trend chart, AI roast card, two sheets, one popover) is also frozen. These items are listed below but not changed.

## 1. Screen inventory

| Screen | Presentation |
|---|---|
| `ContentView` | `TabView` (5 tabs); `.fullScreenCover` onboarding; `.sheet(item:)` new-place prompt (own `NavigationStack`) |
| Overview `SummaryView` | Tab root. `.sheet` ImportView, `.sheet` SpendingReportFlow, `.popover` card info, push `EntriesListView` (card tap), push `CategoryBreakdownView` (from `CategoryShareCard`) |
| Spending report | Sheet → `NavigationStack` (accounts → `ReportPeriodPicker` push → full-screen overlay `SpendingReportScreen`); nested `.sheet` `ShareFileSheet` (UIKit) = stacked sheet |
| Activity | Tab root. Push `EntryDetailView`; `.sheet` ImportView |
| Categories tab `PlacesView` | Tab root. Push `PlaceDetailView`; push `CategoriesView` (→ `.sheet` `CategoryEditor` ×2) |
| Plan | Tab root. Four `.sheet`s (`GoalEditor`, `BudgetEditor`); push `InsightsView` |
| Settings | Tab root. Push `AutomationGuideView`, account `Form`, `CategoriesView`; `.sheet` ImportView |
| Onboarding | `.fullScreenCover` (intentional) |

## 2. Design inconsistencies

| # | Finding | Impact | Effort |
|---|---|---|---|
| 2.1 | No spacing scale: 2, 3, 4, 6, 8, 10, 12, 14, 16, 18, 20, 24, 32 used ad hoc | high | M |
| 2.2 | Radii hardcoded: 5, 6, 10, 12, 14, 16, 18, 22, 24, 26, 28 (`Theme.radius`), 40 (`drawerRadius`) | high | M |
| 2.3 | Non-continuous radii: `RoundedRectangle(cornerRadius: 2/3)` in `SummaryView`, `ReportBlocks`, `BudgetBurnView` | low | S |
| 2.4 | Fixed font sizes (break Dynamic Type): `BudgetBurnCard` 34, `OnboardingView` 46 and `half*0.4`, `MoneyHero` (size param), `GlyphTile` symbol, `AccountCardView` 26 (protected) | high | S |
| 2.5 | Colors are code-defined in `Theme` (no asset catalog); duplicated near-identical values (`surface` 1C1D20 vs `tile` 1C1D21); hardcoded `.black`/`.white`/`Color.red`/`Color(rgb:)` in views | med | M |
| 2.6 | Shadows: `softShadow` called with 5 different radius/y pairs; one fixed 0.10 alpha, no dark-mode handling | med | S |
| 2.7 | Card surfaces rebuilt per screen (`Theme.tile` + radius + padding) in `Plan`, `InsightsView`, `SummaryCard`, report blocks | med | M |
| 2.8 | Button styles: mix of `.plain`, `.borderless`, none; no shared press state; touch targets set ad hoc (44 on some) | high | M |
| 2.9 | Icon weight mixed (`.medium`, `.semibold`, `.bold`) for the same role | low | S |
| 2.10 | Amounts missing `.monospacedDigit()`: some report KPI and other-currency rows (to re-verify per file) | low | S |
| 2.11 | `Theme.drawer` hardcoded as sheet background (conflicts with iOS 26 system sheet material) | med | S |

## 3. Motion inventory

Existing: `.snappy(duration: 0.25/0.3/0.35)` (11 sites), `.snappy` default, `easeOut 0.25`, `easeInOut 0.4/0.6/1.2`, `spring(response:dampingFraction:)` (BudgetBurn). `withAnimation {}` bare in `StatementReminders`. `.contentTransition(.numericText())` on 2 amounts, `.sensoryFeedback(.selection)` on 1 chart. Reduce Motion handled in only `BudgetBurnView` and `OnboardingView`. Overview `.animation(_, value:)` uses are scoped correctly.

| # | Abrupt or inconsistent change | Impact | Effort |
|---|---|---|---|
| 3.1 | No shared curves or durations; 6 different timings | high | M |
| 3.2 | Press state: none on cards, goal/budget rows, chips, add buttons | high | S |
| 3.3 | Amount changes (Plan blocks, goal %, budget left, category shares, detail amount) jump | med | S |
| 3.4 | Report loading → content swaps instantly; blocks appear all at once; AI-written text has no reveal | high | M |
| 3.5 | Plan sections, goals, budgets appear with no entrance; goal/budget bars jump | med | S |
| 3.6 | `PillPicker` selection has no moving indicator (Overview's own toggles do, but are protected) | med | S |
| 3.7 | Activity category chips animate only via `withAnimation` on the closure; no haptics anywhere except one | med | S |
| 3.8 | Delete from Activity list, category edits, reminder dismissal use default animation | low | S |
| 3.9 | Sheet content snaps in; no header-then-content sequence | med | S |
| 3.10 | Charts (`TrendCard` bars, `SegmentBar`, progress capsules) draw fully formed | med | M |
| 3.11 | Row taps in Activity/Places push with no hero relation | med | M |
| 3.12 | Empty states static; `PlanView.emptyTile` is custom, not `ContentUnavailableView` | low | S |

## 4. Sheet inventory

| Sheet | Presenter | Detents | Corner radius | Drag indicator | Background | Header | Dismiss |
|---|---|---|---|---|---|---|---|
| `ImportView` ×3 | Overview*, Activity, Settings | system default (large) | default | default (hidden) | default | NavBar, Cancel + Import | Cancel / swipe, no dirty guard |
| `SpendingReportFlow` | Overview* | default | 40 | visible | `Theme.drawer` | NavBar Close, custom `DrawerHeader` deeper | swipe |
| `ShareFileSheet` | report (stacked) | medium, large | default | default | default | none (UIKit) | completion handler |
| `GoalEditor` ×2 / `BudgetEditor` ×2 | Plan | default | default | default | default | NavBar Cancel + Save | Cancel / swipe, no dirty guard |
| `CategoryEditor` ×2 | Categories list | default | default | default | default | NavBar Cancel + Save | Cancel / swipe, no dirty guard |
| Place prompt | `ContentView` | default | default | default | default | NavBar Done only | Done / swipe |
| Card info `.popover` | `CardsRow`* | popover | n/a | n/a | n/a | none | tap away |

\* Presented from `SummaryView.swift` (protected).

Differences: five different header layouts, three corner radii, one drag indicator, one custom background, no `scrollDismissesKeyboard`, no dirty-form protection, one stacked sheet.

## 5. Pushes that should become sheets

| Push | Kind | Action |
|---|---|---|
| Activity row → `EntryDetailView` | detail | sheet |
| `EntriesListView` row → `EntryDetailView` | detail | sheet |
| Places row → `PlaceDetailView` | detail | sheet |
| `CategoryShareCard` row → `CategoryBreakdownView` | detail | sheet |
| Plan "See all" → `InsightsView` | detail | sheet |
| Settings → `AutomationGuideView` | detail | sheet |
| Settings → account `Form` | form | sheet |
| Overview card → `EntriesListView` | detail | frozen (protected) |
| `CategoriesView` (Places toolbar, Settings) | management list hosting editor sheets | keep push (converting would stack editors) |
| Report: accounts → period | same-sheet step | keep (already inside one sheet) |
| Entry from `PlaceDetailView` / `CategoryBreakdownView` / `EntriesListView` inside a sheet | second level | keep push inside the sheet |

## 6. Accessibility and performance

| # | Finding | Impact | Effort |
|---|---|---|---|
| 6.1 | Fixed font sizes (see 2.4) don't scale | high | S |
| 6.2 | Reduce Motion ignored in most animations | high | M |
| 6.3 | `accessibilityReduceTransparency` not handled (translucent surfaces, soft shadows) | low | S |
| 6.4 | Charts have no `accessibilityChartDescriptor` (`TrendCard`, Overview trend*) | med | M |
| 6.5 | Icon-only buttons are labelled (good); amounts rely on text; `GoalCard` combines children so progress reads as raw text | med | S |
| 6.6 | `contentShape` was missing on Activity chips and the Plan add button (PillPicker already had it) | low | S |
| 6.7 | `AnyLayout` use in `SummaryView` (fine). `AnyView` only in `ReportPDF` renderer (needed). | low | – |
| 6.8 | `GeometryReader` for progress bars in lists (`PlanView`, `ReportBlocks.ShareRow`, `CategoryBreakdownView`); each re-evaluates on layout. Acceptable (small lists), could use `containerRelativeFrame` | low | S |
| 6.9 | Activity `List` rebuilds `DaySection.group` on each body evaluation (every keystroke in search); heavy on large ledgers | med | M |
| 6.10 | Dynamic Type: `GlyphTile` and `HStack` rows with `fixedSize` amounts can clip at AX sizes | med | M |
| 6.11 | Color-only state (budget bar over/under uses color; text also present) | low | – |
| 6.12 | No previews for empty/loading/error states | low | S |

## Deliberately not changed

- Business logic, models, parsers, LLM pipeline, widgets.
- Protected files and anything inside them (see top).
