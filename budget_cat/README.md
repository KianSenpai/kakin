# BudgetCat

Artboard `BudgetCat` (360×220, transparent). State machine `Main`, 60 fps.
Source: `scene.rml`. Build a signed `.riv`: `rive login`, then `rive . --publish`.

## View model properties

| Property | Type | Notes |
|---|---|---|
| `state` | enum `CatState` | calm, alert, danger, lifeSupport, thinking (default) |
| `bubbleText` | string | Kept for compatibility; unused now the bubble is removed |
| `bodyColor` | color | Body, ears, tail, paws, pupils |
| `featureColor` | color | Eye whites, mouth, nose (inverse of body) |
| `pressure` | number 0–1 | Scales shake amplitude |
| `poke` | trigger | State-specific reaction; ignored during entry reaction |
| `reduceMotion` | boolean | Cuts shakes and bounces; keeps blink and fades |

Bind the default instance at runtime (auto-bind), or colors render black.

## States

- **thinking**: head tilt, eyes look up, question-mark tail curl.
- **calm**: slow breath, half-lidded eyes, soft smile, lazy tail, random blinks, yawn.
- **alert**: upright and tall, wide eyes, flat mouth, stiff tail, fast breath.
- **danger**: worried frown, sweat drop, trembling body, flat ears.
- **lifeSupport**: slumped, X eyes, tongue, wavy mouth, heart monitor, med cross, wheeze.

## State machine layers

- `Pose`: looping base pose, blended by `state` (0.55 s eased blend).
- `Reactions`: entry one-shots and poke reactions.
- `Blink`: randomized blinking.
- `Tremble`: danger shake, lifeSupport wheeze.
- `IdleVariety`: random ear flick, tail chase, calm yawn.

## Notes

- All keyframes use eased (cubic) interpolation.
- `pressure` affects shake only, not breath speed.
