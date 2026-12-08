# 27. The water tracker morphs one 20-point outline between vessels

Status: Accepted

## Context

The water screen draws a vessel that changes with the amount poured, from an espresso cup to a jug, with liquid that sloshes.

## Decision

- There are five keyframes in the order of `KEYFRAME_SIZES`: 0 espresso cup (100 ml), 1 tumbler (325 ml), 2 tall glass (550 ml), 3 bottle (775 ml), 4 jug (1000 ml).
- Shapes are morphed point by point, so point i must be the same landmark in every keyframe: 0 rim left, 2 rim center, 4 rim right, 5 to 9 the handle (root top, outer upper, apex, outer lower, root bottom), 12 base right, 13 and 14 base center right and left, 15 base left. A vessel without a handle collapses those points onto its right wall (the tumbler) or uses them for its neck and shoulder (the bottle); the bottle's cap takes the rim slots and the jug's spout tip takes rim left. `WALLS` names indices of this layout.
- In Loaded motion the arc waits for the poured water to arrive, then surges just past its new length and rings out on reaching the goal, and the pour stream is drawn over both cup and ring, outside the ring's card, which would clip it. The landing liquid leans a little over two swings a second (`sin(secs * 14)`), the slosh rate.
- Undo is an action row, as in iOS lists, so every amount keeps one right edge.

## Consequences

A new vessel must place its 20 points on the same landmarks, or the morph tears.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Landing.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Water.kt`
