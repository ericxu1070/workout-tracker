package dev.gzclp.tracker.form

import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan2

/**
 * Each joint's angles in degrees, by name: what a pose asks of the body, to hold against what a person can do. Sides are
 * " L" and " R". A hinge's bend is signed about its own axis, so one bent the wrong way is negative.
 */
internal fun Poser.angles(): Map<String, Double> {
    val out = LinkedHashMap<String, Double>()
    fun deg(r: Double) = r / DEG
    fun between(a: V, b: V) = deg(acos((a dot b).coerceIn(-1.0, 1.0)))
    // How far [child] has turned about its own length from where the least turn from [parent]'s direction leaves it.
    fun twist(py: V, pz: V, child: Frame): Double {
        val k = (py cross child.y)
        val z = if (k.len < 1e-9) pz else pz.turn(k.unit(), between(py, child.y))
        return deg(atan2((z cross child.z) dot child.y, z dot child.z))
    }
    val chest = this[Bone.CHEST]; val pelvis = this[Bone.PELVIS]; val head = this[Bone.HEAD]
    out["neck bend"] = between(chest.y, head.y)
    out["neck turn"] = twist(chest.y, chest.z, head)
    out["spine bend"] = between(pelvis.y, chest.y)
    out["spine turn"] = twist(pelvis.y, pelvis.z, chest)
    for (s in SIDES) {
        val n = if (s == L) " L" else " R"
        val a = this[Bone.arm(s)]; val f = this[Bone.forearm(s)]; val h = this[Bone.hand(s)]
        out["elbow$n"] = deg(atan2(f.y dot a.z, f.y dot a.y))
        // 0 with the palm turned forward of a hanging arm (supine), 90 thumb forward, 180 palm back (prone).
        val zc = (a.x cross f.y).unit(a.z)
        out["forearm$n"] = (s * deg(atan2((zc cross f.z) dot f.y, zc dot f.z))).let { if (it <= -90) it + 360 else it }
        // Positive bends the back of the hand toward the forearm.
        out["wrist$n"] = deg(atan2(-(h.y dot f.z), h.y dot f.y))
        out["wrist side$n"] = deg(asin((h.y dot f.x).coerceIn(-1.0, 1.0)))
        val dir = a.y
        out["arm behind$n"] = deg(asin((-(dir dot chest.z)).coerceIn(-1.0, 1.0)))
        out["arm across$n"] = deg(asin((-s * (dir dot chest.x)).coerceIn(-1.0, 1.0)))
        out["arm turn$n"] = s * twist(-chest.y, chest.z, a)
        val t = this[Bone.thigh(s)]; val sh = this[Bone.shin(s)]; val ft = this[Bone.foot(s)]; val toes = this[Bone.toes(s)]
        out["knee$n"] = deg(atan2(-(sh.y dot t.z), sh.y dot t.y))
        out["hip raise$n"] = between(-pelvis.y, t.y)
        out["hip behind$n"] = deg(asin((-(t.y dot pelvis.z)).coerceIn(-1.0, 1.0)))
        out["hip across$n"] = deg(asin((-s * (t.y dot pelvis.x)).coerceIn(-1.0, 1.0)))
        out["hip turn$n"] = s * twist(-pelvis.y, pelvis.z, t)
        // Positive lifts the toes toward the shin.
        out["ankle$n"] = deg(atan2(-(ft.y dot sh.y), ft.y dot sh.z))
        out["ankle side$n"] = deg(asin((ft.y dot sh.x).coerceIn(-1.0, 1.0)))
        out["toes$n"] = deg(atan2(toes.y dot ft.z, toes.y dot ft.y))
    }
    return out
}

/** Each joint's range in degrees, as [angles] measures it. */
internal val RANGE = mapOf(
    "neck bend" to (0.0 to 70.0), "neck turn" to (-85.0 to 85.0), "spine bend" to (0.0 to 95.0), "spine turn" to (-60.0 to 60.0),
    "elbow" to (-5.0 to 155.0), "forearm" to (-15.0 to 195.0), "wrist" to (-80.0 to 95.0), "wrist side" to (-35.0 to 35.0),
    "arm behind" to (-90.0 to 70.0), "arm across" to (-90.0 to 75.0), "arm turn" to (-180.0 to 180.0),
    "knee" to (-5.0 to 160.0), "hip raise" to (0.0 to 140.0), "hip behind" to (-90.0 to 35.0), "hip across" to (-90.0 to 35.0),
    "hip turn" to (-180.0 to 180.0), "ankle" to (-75.0 to 48.0), "ankle side" to (-40.0 to 40.0), "toes" to (-45.0 to 95.0),
)
