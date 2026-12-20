# 17. The figure's bodies are baked from MakeHuman, faceless and refitted to the app's rig

Status: Superseded by ADR 108 (the cutover): tools/body-mesh.py and FigureBake.kt were deleted

## Context

`tools/body-mesh.py` builds the skinned bodies from MakeHuman assets (see `NOTICE`), and `FigureBake.kt` fits them to the app's rig and writes the binary the app reads. The bodies must bend cleanly in every move on a phone-sized render.

## Decision

- Scale and rig: MakeHuman's 1.67 m figure, in decimetres, is scaled to the 1.75 m of Build, and the waist and chest joints sit at Build's heights. Hand and foot frames move so palm and sole lie where Poser puts them (palm 0.022 m from the wrist axis, sole 0.075 m below the ankle, toes 0.02 m below their joint). The shoulder joint and a relaxed arm's hang copy Poser's (raised 4 degrees, 20 degrees forward), and the arm's flesh moves 55% of the way from the rig's shoulder to Poser's, because moving it all shrugs the shoulders to the ears overhead and moving none leaves them unsquared.
- Bodies: MakeHuman's young adult made athletic through its muscle and weight sliders (the man at muscle 1 and weight 0.2, the woman at 0.8 and 0.35), with a few measured tweaks. A woman's targets are smoothed between the legs, because fine detail there bulges at the front or shows between the glutes at the bottom of a squat; the chest is smoothed round each breast so the single nipple vertex does not read as a point; abs are cut as shallow grooves after smoothing, because deeper ones break into blotches narrower than their triangles.
- The head is a plain faceless solid, the same on every body, cut `NECK_CUT` below the head joint and closed with a blended surface so neither end creases. A ball cannot show which way it is turned and an egg barely does; set `HEAD=egg` in the script's environment and rebake to try the egg.
- Skin weights: shoulder weights spread less far than the hips because a wide spread thins a far-turned shoulder. Below the hip joints the pelvis hands the crotch to the thighs, half and half across the middle, because left on the pelvis it hangs out as a bump in a squat; bodies whose glutes sit close get less cleft fill. Each step down a twisting joint's child is its own bone, emitted for every step so every body has the same bones.
- Decimation runs on the plain mesh the weights were made on, because a body's targets press the thighs together and the weight steps between the legs would collapse and tear as they part. Vertices are spent on the trunk, the folding joints and the strip between the thighs rather than fingers and toes, and vertices shared between bones count for more because they bend. Below the neck the body keeps 13,314 triangles, what it had with MakeHuman's head on.
- Fitting in `FigureBake.kt`: a bone's stretch applies only between its joint and the next; only the back is moved onto the loft, capped at `BACK_MOST` (2.5 cm), because moving a body's 6 cm hollow onto the pieces' flat back made a board with ripples; the thigh is fitted twice because a deadlift bar clears its front by a hair; per-level extremes are smoothed along the part and clamped to the level's extremes so flesh is neither ridged nor thrown past the loft; the bytes are written in exactly the order `Figure` reads them.
- Mesh conventions relied on: `base.obj` lists the body's vertices first, the level band is twice the vertex spacing so no level is empty, and the head cap is wound the same way as the body.

## Consequences

Any change to the body is a rebake through both tools; the review sheets show the extreme poses (shoulders turned furthest across the chest, legs spread widest).

## Code paths

- `app/src/test/java/dev/gzclp/tracker/form/FigureBake.kt`
- `tools/body-mesh.py`
