# 16. The 3D figure is posed so that nothing passes through the body

Status: Accepted

## Context

Every exercise and stretch shows a 3D figure. Moves were first authored on a figure of simple pieces and now also drive a fuller skinned mesh. A figure that clips through itself, its gear or the floor reads as wrong, so the posing code solves for contact and clearance rather than playing fixed keyframes.

## Decision

- Conventions. Forearm turn: 0 is palm forward of a hanging arm (supine), 90 thumb forward, 180 palm back (prone). Positive wrist bends the back of the hand toward the forearm; positive ankle lifts the toes toward the shin. A left limb's outside is its frame's -x, a right one's +x. Rig lengths are defined as: `PELVIS` hip joints up to the base of the spine, `CHEST` up to the base of the neck, `HIP` each hip joint out from the middle, `SHOULDER_DROP` shoulder joints below the base of the neck, `GRIP` wrist to the middle of a closed fist, `ANKLE` ankle joint above the sole, `BALL` ankle to the ball of the foot, `TOE` toe joint above the sole where the foot hinges. The per-bone slice table in `Elbows.kt` is packed as the first slice's start along the bone, then per slice the ellipse's centre and half-width across x, then z; the per-bone ball is centre across x, along, across z, then radius. A loft lists each ring's corners in order from +x, so a level's first two corners give its ellipse.
- Contact is with the skin, not the bones: bars land on the chest's own skin however deep the chest, handles stop a fist's depth off the stomach, plates rest on the skin, bands hang off the body's front sampled in 2 cm slices with clearance up and down so they clear sloped surfaces, walls and frames stand where the skin reaches furthest and stay there.
- Clearance rules: hanging arms stand at least a set angle out from the body however far they swing forward, easing off before level; dumbbells clear the thighs and elbows come in to the ribs when curled; overhead arms pass beside the head, never through it; palms that would cross the forearm's own line stay thumbs back; seats end behind the knees; the armpit is one surface down to 15 cm under the shoulder joint.
- Continuity: the elbow aims at its end position from the start so the arm's roll is set while the arm is still straight; a twist is taken as the equivalent nearest the move's own so flesh never flips a full turn; a child bone's twist is spread in steps along it because linear blending collapses a joint twisted far; elbow and hand turn are capped per step through a move, a flow's last step wraps to its first, and a flow runs straight through 0 to 1 once a period; poses are joined by a smooth spline because straight runs corner at each step, which a near-straight knee shows as a snap; knees turn smoothly between standing and plank so a straight leg's roll never flips at a count.
- Solving: turns away from the pose's own or the previous step cost 0.05 and 0.1 per degree; a hand left short of its mark costs as much as a centimetre of arm in the body per tenth of a millimetre; from an unturned elbow every way round is tried, from a turned one only near it. Searches rely on monotonic relations (folding further only brings the shoulders closer to the wrists) and bisect. Fixed per-move solves are done once and cached.
- Mesh versus pieces: moves were set on the pieces, and a mesh is fuller, so where its skin dips into the floor the whole pose rises out of it (hands, feet, held-up poses and dips under 1 mm excepted), a fuller seat folds further, a fuller armpit turns the chest back onto a roller, a fuller hand or forearm is lowered or iterated (up to 6 solves) until it rests.
- Joint ranges: an ankle bent far lifts its heel; the back hip opens only so far before the pelvis tips and the low back arches; hands stay well inside arm's length because a straight arm snaps as it bends near full reach. Measured constants keep their sources: the heel is a 2.5 cm circle 5 cm behind and below the ankle; a rounded back rolls about 0.2 m a radian; the chest drops about 6.5 mm a degree as the body tips; a palm on the upper back lies 0.1 behind the spine; the leg press feet sit 19 cm up a 45-degree platform.
- Particular poses: on a box the body slopes, so the feet stand further back, the chest comes down to the box's near edge, and the arms start square to the body rather than upright. Lying on the side, the shoulder stands wider than the hip, so the ribs bow up off the floor. A worked muscle lights full where it is worked and dims ring by ring along the limb (the calf full, dimmer past the knee, dark at the hip).
- Gear such as a sled and its rails is drawn so it stays in view and the card keeps the figure large.
- The clipping test measures every move against the mesh: buried skin is searched near to far from a crease, the search radius is r plus 3 cm (few triangle edges are longer), depth is capped at 5 cm, triangles are gridded in 15 mm cells along the pose's thinnest axis, the skin graph is found once per body, each thread poses its own figure, a tolerance of a twentieth of a degree absorbs poses set exactly on a limit, a rep is stepped by its quicker way out or back, and a flow must end where it starts. The figure tests pin the fist's grip on a 28 mm bar, the crotch strip from 5 cm under the hip joints, and a 0.15 floor on shoulder girth.
- Test cost: the clipping sweep is three classes over the shared `ClippingTest`, `ClippingAthleticTest`, `ClippingBodybuilderTest` and `ClippingNormalTest`, each the man and the woman of one build, so test forks can run them side by side; `--tests 'dev.gzclp.tracker.form.Clipping*'` runs them all, and a new build needs a class of its own. A speed-up keeps every measurement exactly: `Clip` works out each triangle's edges and normal once per pose with the same arithmetic, ranks the skin a buried vertex is behind by distance and then by the order it was found, as the stable sort it replaced did, and the grid's cell size changes only which triangles are tried, not the answer. `Figure.pose` skins only the vertices of the bones asked for and the twist steps they use. The figure and form tests pose each move once per frame, one move per thread, and report in move order; `FigureFormTest` runs on the plain JVM because nothing it checks needs Android. The `SWEEP` files at full precision and the `FIGURE` lines `FigureTest` prints are what shows a change kept every result.

## Consequences

A new move is authored against these rules and must pass the clipping test on every body; the constants above are measurements, not tuning knobs.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/form/Accessories.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Body.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Bodyweight.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Elbows.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Figure.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Joints.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Mobility.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Motions.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Rig.kt`
- `app/src/main/java/dev/gzclp/tracker/form/Stretches.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FigureFormTest.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FigureSheets.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FigureTest.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FocusTest.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FormTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/form/Clip.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/form/ClippingTest.kt`
