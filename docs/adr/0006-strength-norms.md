# 6. Strength standings come from fitted meet norms

Status: Accepted

## Context

The Percentile view places a lift against lifters of the same sex, body weight and age. The norms are fitted offline by `tools/strength-norms.py` from competition data and drawn as a density curve.

## Decision

- Fitting: age from a birth year alone is accepted as good to within a year. The age curve is measured from the prime years (24 to 34), with their mean offset moved into the median so the two terms are identifiable. The correction grid is refined for three rounds because bilinear reading blurs each cell's median. The spread `s` is half the 16th to 84th percentile span: one standard deviation for a bell curve, and steady against outliers. First-meet medians for a 90 kg man of 30 come to about 185, 120 and 220 kg.
- The density is unimodal near the median with no second hump worth 5% of the peak. It is 0 at a lift of 0, where the span would otherwise be 0/0 and blank the whole line.
- The plot spans the 0.5th to 99.5th percentile, plus up to a quarter more for a lifter outside that; one further out is drawn at the edge so the curve never shrinks to a sliver. Two 1-2-1 smoothing passes remove the kinks a quantile table leaves without moving the hump. The median is always labeled; the 10th and 90th only where their names clear it.
- Percentile rank rounds down, matching the curve's marks.
- With no birth year yet, the first step lands on age 30, and the field is wide enough for "Not set" so the steppers do not shift.
- A lift opened from Strength opens on its Percentile view, which is what Strength was showing.

## Consequences

Refitting the norms changes standings for every user; the tests pin the curve's shape and the rounding rule.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/engine/Norms.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Standing.kt`
- `app/src/test/java/dev/gzclp/tracker/engine/NormsTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/StandingTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StandingCurveTest.kt`
- `tools/strength-norms.py`
