# Kakin brand spec

Direction: **Pop Evolved** (expressive, rounded, cat-led).

## Rule

Each screen uses violet plus **one** accent. The cat and category colors are exempt.

## Color (`Theme`, `AppColor`)

| Role | Token | Light | Dark |
|---|---|---|---|
| Brand (per tab, `BrandPage`) | `Theme.brand` | Overview `#8B2CF5`, Activity `#2F6BFF`, Plan `#0A9F5B`, Settings `#FF4F3D` | `#B98BFF`, `#7FA6FF`, `#3DDC8E`, `#FF8A7A` |
| Brand deep | `Theme.brandDeep` / `brandDeeper` | per-tab base / deeper | same |
| Accent yellow | `Theme.accent` | `#FFD60A` | same |
| Positive mint | `Theme.mint` | `#3DEB9B` | same |
| Alert pink | `Theme.pink` | `#FF3D8B` | same |
| Warning text | `Theme.accentText` | `#D91E36` | `#FF5D73` |
| Pale | `Theme.pale` | `#D3DAE5` | same |
| Surfaces and ink | `AppColor` | asset catalog | asset catalog |

Vibe states: `vibeCalm`, `vibeAlert`, `vibeDanger`, `vibeLifeSupport`. Speech bubble: `bubbleInk`, `bubbleStroke`, `bubbleMuted`.

## Type (`AppFont`)

- Display and amounts: SF Rounded, semibold or bold, `monospacedDigit`.
- Body and labels: SF Pro, Dynamic Type text styles only.
- Fixed sizes: only through `@ScaledMetric`.

## Spacing (`Spacing`)

`xxs 4`, `xs 8`, `sm 12`, `md 16`, `lg 20`, `xl 24`, `xxl 32`, `huge 40`, `jumbo 56`, `hero 64`, `banner 96`, `dock 112`. A 2 pt gap is allowed for tight text pairs.

## Radius (`Radius`)

`xxs 4`, `xs 8`, `sm 12`, `md 16`, `lg 20`, `xl 24`, `card 28`, `sheet 40`.

## Components

- Cards: `SummaryCard` or the Overview card style (`Theme.surface`, `Radius.xl`).
- Progress: `FractionBar`. Segments: `SegmentBar`.
- Touch targets: at least `TouchTarget.minimum` (44).

## Signature detail

Oversized color blocks and the budget-reactive cat. One per screen.
