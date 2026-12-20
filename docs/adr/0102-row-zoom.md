# 102. An exercise page grows from the library row that opened it

The Flutter port follows Kotlin's BackStack and ADR 22 for the exception to DESIGN rule 6. This supersedes ADR 39's note about the missing shared element. Account, Strength and History still push the same lift from the side. The Track menu keeps its separate circular reveal (ADR 49). The controls use Pressable and have no ink splash.

Pages gives each exercise in the library a stable key. Only the library's callback passes it to the lift route. A key survives a row moving from the unlogged list into the log. Each frame uses the current row bounds in the navigator overlay, including the part of a partially visible row beyond the screen. A missing or completely offscreen row gets Kotlin's centered 85% fallback.

The route controller supplies one fraction to the clip, width scale, dimming, page and name fades and the linear Hero flight. Ordinary pushes and pops run Motion.zoom with Compose's float threshold of 0.01 and velocity threshold of 0.01 per 16 ms. Predictive Back takes the system fraction directly. A cancellation restores the page immediately. A commit continues from the last finger position at the rate of Kotlin's 300 ms swipe tween. Flutter's default commit would restart at full size. Remove animations skips the simulation and lets the system deliver a plain pop.

ADR 76's spring proofs and replays cover Motion.zoom. RowZoom.lean proves the frame endpoints, swipe reversal, fade thresholds, dimming bound and fallback width over rationals. The C tie in row_zoom_test.dart compares the fractions. The widget tests measure the actual frame and shared figure and drive Android's back gesture channel. The proofs do not model Flutter layout or the platform gesture dispatcher.
