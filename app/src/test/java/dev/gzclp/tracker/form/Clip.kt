package dev.gzclp.tracker.form

import java.util.BitSet
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** A pose's worst fault of one kind: how [deep] in metres, and [what] runs into what. */
internal class Fault(val deep: Double = 0.0, val what: String = "")

/**
 * Measures a posed [Figure] for skin that is inside something: another part of the body, a piece of gear, or the floor.
 *
 * A vertex is buried when a point a millimetre off the skin there is inside the closed mesh (an upward ray from it leaves
 * through the surface an odd number of times). How deep is its distance to the nearest skin it is not [JOINED] to, when it
 * lies behind that skin. Skin joined to it is the same sheet folding at a joint, which flesh does, so a crease is not a
 * fault; nor are the fingers of one hand or the toes of one foot against each other.
 *
 * Gear is rods, boxes and balls, so a vertex's depth in one is exact. A thin rod can pass between two vertices, so its
 * axis is sampled too. The fist around the handle it grips is left out: it is closed tighter than the bar on purpose.
 */
internal class Clip {
    private val mesh = Figure.mesh
    private val nv = mesh.verts
    private val nt = mesh.tris
    private val tri = IntArray(mesh.tri.size) { mesh.tri[it].toInt() and 0xFFFF }
    private val lead = Figure.lead
    val pos = FloatArray(nv * 3)
    private val norm = FloatArray(nv * 3)
    private val around: Array<IntArray>
    private val joined: Array<BitSet>
    private val own: Array<BitSet>

    /**
     * The worst of each kind in the pose last [measure]d: skin in the skin of a part it shares no joint with, in that of one
     * it does (a [fold]), in rigid gear, in padded gear, and under the floor.
     */
    var self = Fault(); private set
    var fold = Fault(); private set

    /** Every fold in that pose, by what is in what: how deep, in metres. */
    val folds = HashMap<String, Double>()
    var hard = Fault(); private set
    var soft = Fault(); private set
    var floor = Fault(); private set

    init {
        // The same for every figure of one body, and slow to find, so found once.
        val skin = SKINS.computeIfAbsent(Figure.shape) { skin() }
        around = skin.around; joined = skin.joined; own = skin.own
    }

    private class Skin(val around: Array<IntArray>, val joined: Array<BitSet>, val own: Array<BitSet>)

    private fun skin(): Skin {
        val at = Array(nv) { ArrayList<Int>() }
        val next = Array(nv) { HashSet<Int>() }
        for (t in 0 until nt) for (e in 0..2) {
            val a = tri[t * 3 + e]; val b = tri[t * 3 + (e + 1) % 3]
            at[a] += t; next[a] += b; next[b] += a
        }
        val rest = mesh.pos
        fun far(a: Int, b: Int) = sqrt(sq((rest[a * 3] - rest[b * 3]).toDouble()) + sq((rest[a * 3 + 1] - rest[b * 3 + 1]).toDouble()) + sq((rest[a * 3 + 2] - rest[b * 3 + 2]).toDouble()))
        // Along the skin at rest, by its edges: Dijkstra out to JOINED from every vertex.
        val best = DoubleArray(nv) { Double.MAX_VALUE }
        val own = Array(nv) { BitSet(nv) }
        val joined = Array(nv) { from ->
            val set = BitSet(nv)
            val seen = ArrayList<Int>()
            val open = java.util.PriorityQueue<Pair<Double, Int>>(compareBy { it.first })
            best[from] = 0.0; seen += from; open += 0.0 to from
            while (open.isNotEmpty()) {
                val (d, v) = open.poll()
                if (d > best[v]) continue
                set.set(v)
                if (d < OWN) own[from].set(v)
                for (u in next[v]) {
                    val to = d + far(v, u)
                    if (to < JOINED && to < best[u]) { if (best[u] == Double.MAX_VALUE) seen += u; best[u] = to; open += to to u }
                }
            }
            for (v in seen) best[v] = Double.MAX_VALUE
            set
        }
        return Skin(Array(nv) { at[it].toIntArray() }, joined, own)
    }

    private fun x(v: Int) = pos[v * 3].toDouble()
    private fun y(v: Int) = pos[v * 3 + 1].toDouble()
    private fun z(v: Int) = pos[v * 3 + 2].toDouble()
    private fun at(v: Int) = V(x(v), y(v), z(v))
    private fun bone(v: Int) = Bone.entries[lead[v]]

    /** The fingers of one hand, or one foot and its toes: parts that lie against each other by nature. */
    private fun kin(a: Int, b: Int): Boolean {
        val p = bone(a); val q = bone(b)
        return SIDES.any { s -> (p == Bone.hand(s) && q == Bone.hand(s)) || ((p == Bone.foot(s) || p == Bone.toes(s)) && (q == Bone.foot(s) || q == Bone.toes(s))) }
    }

    // The triangles by the cell they stand over, seen along the axis the pose is thinnest in ([ray]): rays cast along it cross the fewest.
    private var ray = 1; private var pu = 0; private var pw = 2
    private var u0 = 0.0; private var w0 = 0.0; private var nu = 0; private var nw = 0
    private var cell = IntArray(0); private var inCell = IntArray(0)
    private fun c(v: Int, k: Int) = pos[v * 3 + k].toDouble()
    private fun V.c(k: Int) = if (k == 0) x else if (k == 1) y else z

    private fun plan() {
        val a = DoubleArray(3) { 1e9 }; val b = DoubleArray(3) { -1e9 }
        for (v in 0 until nv) for (k in 0..2) { a[k] = min(a[k], c(v, k)); b[k] = max(b[k], c(v, k)) }
        ray = (0..2).minBy { b[it] - a[it] }
        pu = (ray + 1) % 3; pw = (ray + 2) % 3
        u0 = a[pu]; w0 = a[pw]
        nu = ((b[pu] - u0) / PLAN).toInt() + 1; nw = ((b[pw] - w0) / PLAN).toInt() + 1
        if (cell.size < nu * nw + 2) cell = IntArray(nu * nw + 2)
        cell.fill(0, 0, nu * nw + 2)
        fun each(t: Int, f: (Int) -> Unit) {
            val p = tri[t * 3]; val q = tri[t * 3 + 1]; val r = tri[t * 3 + 2]
            val i0 = ((minOf(c(p, pu), c(q, pu), c(r, pu)) - u0) / PLAN).toInt(); val i1 = ((maxOf(c(p, pu), c(q, pu), c(r, pu)) - u0) / PLAN).toInt()
            val k0 = ((minOf(c(p, pw), c(q, pw), c(r, pw)) - w0) / PLAN).toInt(); val k1 = ((maxOf(c(p, pw), c(q, pw), c(r, pw)) - w0) / PLAN).toInt()
            for (i in i0..i1) for (k in k0..k1) f(i * nw + k)
        }
        for (t in 0 until nt) each(t) { cell[it + 2]++ }
        for (n in 2 until nu * nw + 2) cell[n] += cell[n - 1]
        if (inCell.size < cell[nu * nw + 1]) inCell = IntArray(cell[nu * nw + 1])
        for (t in 0 until nt) each(t) { inCell[cell[it + 1]++] = t }
    }

    /** Whether [q] is inside the mesh: a ray from it crosses the surface an odd number of times. */
    private fun inside(q: V): Boolean {
        val qu = q.c(pu); val qw = q.c(pw); val qr = q.c(ray)
        val i = ((qu - u0) / PLAN).toInt(); val k = ((qw - w0) / PLAN).toInt()
        if (qu < u0 || qw < w0 || i >= nu || k >= nw) return false
        var n = 0
        val at = i * nw + k
        for (j in cell[at] until cell[at + 1]) {
            val t = inCell[j]
            val a = tri[t * 3]; val b = tri[t * 3 + 1]; val cc = tri[t * 3 + 2]
            val au = c(a, pu); val aw = c(a, pw); val bu = c(b, pu); val bw = c(b, pw); val cu = c(cc, pu); val cw = c(cc, pw)
            val e0 = (bu - au) * (qw - aw) - (bw - aw) * (qu - au)
            val e1 = (cu - bu) * (qw - bw) - (cw - bw) * (qu - bu)
            val e2 = (au - cu) * (qw - cw) - (aw - cw) * (qu - cu)
            if (!((e0 > 0 && e1 > 0 && e2 > 0) || (e0 < 0 && e1 < 0 && e2 < 0))) continue
            if ((e1 * c(a, ray) + e2 * c(b, ray) + e0 * c(cc, ray)) / (e0 + e1 + e2) > qr) n++
        }
        return n % 2 == 1
    }

    /** Whether any skin lies between [q] and [p], but for the last millimetre before [p]. */
    private fun blocked(q: V, p: V): Boolean {
        val len = (p - q).len
        if (len < 2e-3) return false
        val d = (p - q) * ((len - 1e-3) / len)
        val e = q + d
        val i0 = ((min(q.c(pu), e.c(pu)) - u0) / PLAN).toInt().coerceIn(0, nu - 1); val i1 = ((max(q.c(pu), e.c(pu)) - u0) / PLAN).toInt().coerceIn(0, nu - 1)
        val k0 = ((min(q.c(pw), e.c(pw)) - w0) / PLAN).toInt().coerceIn(0, nw - 1); val k1 = ((max(q.c(pw), e.c(pw)) - w0) / PLAN).toInt().coerceIn(0, nw - 1)
        for (i in i0..i1) for (k in k0..k1) for (j in cell[i * nw + k] until cell[i * nw + k + 1]) {
            // Möller and Trumbore's test, for a segment.
            val t = inCell[j]
            val a = at(tri[t * 3]); val ab = at(tri[t * 3 + 1]) - a; val ac = at(tri[t * 3 + 2]) - a
            val h = d cross ac
            val det = ab dot h
            if (abs(det) < 1e-14) continue
            val s = q - a
            val bu = (s dot h) / det
            if (bu < 0 || bu > 1) continue
            val g = s cross ab
            val bv = (d dot g) / det
            if (bv < 0 || bu + bv > 1) continue
            val along = (ac dot g) / det
            if (along > 0 && along < 1) return true
        }
        return false
    }

    /** A ray through an edge miscounts, so a point counts as inside only when one a hair beside it does too. */
    private fun buried(q: V) = inside(q) && inside(q + V(3.7e-4, 2.9e-4, 2.3e-4))

    // The vertices by the cell of space they are in, to find those near a point.
    private val lo = DoubleArray(3); private val dim = IntArray(3)
    private var box = IntArray(0); private val inBox = IntArray(nv)
    private var boxed = false

    private fun boxes() {
        if (boxed) return
        boxed = true
        for (k in 0..2) {
            var a = 1e9; var b = -1e9
            for (v in 0 until nv) { a = min(a, pos[v * 3 + k].toDouble()); b = max(b, pos[v * 3 + k].toDouble()) }
            lo[k] = a; dim[k] = ((b - a) / BOX).toInt() + 1
        }
        val n = dim[0] * dim[1] * dim[2]
        if (box.size < n + 2) box = IntArray(n + 2)
        box.fill(0, 0, n + 2)
        fun of(v: Int) = (((x(v) - lo[0]) / BOX).toInt() * dim[1] + ((y(v) - lo[1]) / BOX).toInt()) * dim[2] + ((z(v) - lo[2]) / BOX).toInt()
        for (v in 0 until nv) box[of(v) + 2]++
        for (c in 2 until n + 2) box[c] += box[c - 1]
        for (v in 0 until nv) inBox[box[of(v) + 1]++] = v
    }

    /** Runs [f] on every vertex within [r] of [q]. */
    private inline fun near(q: V, r: Double, f: (Int, Double) -> Unit) {
        boxes()
        val c = doubleArrayOf(q.x, q.y, q.z)
        val a = IntArray(3) { (((c[it] - r - lo[it]) / BOX).toInt()).coerceAtLeast(0) }
        val b = IntArray(3) { (((c[it] + r - lo[it]) / BOX).toInt()).coerceAtMost(dim[it] - 1) }
        for (i in a[0]..b[0]) for (j in a[1]..b[1]) for (k in a[2]..b[2]) {
            val n = (i * dim[1] + j) * dim[2] + k
            for (m in box[n] until box[n + 1]) { val v = inBox[m]; val d = (at(v) - q).len; if (d < r) f(v, d) }
        }
    }

    /** The point of triangle [t] nearest [p] (Ericson, Real-Time Collision Detection 5.1.5). */
    private fun nearest(p: V, t: Int): V {
        val a = at(tri[t * 3]); val b = at(tri[t * 3 + 1]); val c = at(tri[t * 3 + 2])
        val ab = b - a; val ac = c - a; val ap = p - a
        val d1 = ab dot ap; val d2 = ac dot ap
        if (d1 <= 0 && d2 <= 0) return a
        val bp = p - b; val d3 = ab dot bp; val d4 = ac dot bp
        if (d3 >= 0 && d4 <= d3) return b
        val vc = d1 * d4 - d3 * d2
        if (vc <= 0 && d1 >= 0 && d3 <= 0) return a + ab * (d1 / (d1 - d3))
        val cp = p - c; val d5 = ab dot cp; val d6 = ac dot cp
        if (d6 >= 0 && d5 <= d6) return c
        val vb = d5 * d2 - d1 * d6
        if (vb <= 0 && d2 >= 0 && d6 <= 0) return a + ac * (d2 / (d2 - d6))
        val va = d3 * d6 - d5 * d4
        if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
        val k = 1 / (va + vb + vc)
        return a + ab * (vb * k) + ac * (vc * k)
    }

    /**
     * How deep buried vertex [v] lies, measured from [q] just off its skin, and in what bone's skin: the distance to the
     * nearest skin [q] is behind and has in plain sight (with other skin in between, that skin is not what buries it).
     * Its [own] patch aside, the nearest such skin is what [v] is buried in. Skin [joined] to it, or [kin], is a crease or a
     * closed fist and no fault, so that is 0, as it is when there is none within [REACH].
     */
    private fun depth(v: Int, q: V): Pair<Double, Bone?> {
        val behind = ArrayList<Triple<Double, V, Int>>()
        stamp++
        // Most buried skin lies a few millimetres inside a crease, so look near first and further only when nothing is there.
        var from = 0
        for (r in RINGS) {
            // A triangle with a point within r has a corner within r and its longest edge, which few exceed 3 cm.
            near(q, r + 0.03) { u, _ ->
                for (t in around[u]) if (seen[t] != stamp) {
                    seen[t] = stamp
                    if ((0..2).any { own[v].get(tri[t * 3 + it]) }) continue
                    val a = at(tri[t * 3])
                    val n = (at(tri[t * 3 + 1]) - a) cross (at(tri[t * 3 + 2]) - a)
                    val off = ((q - a) dot n) / n.len
                    // Behind its plane, and no further behind than the search goes.
                    if (off >= 0 || off < -REACH) continue
                    val on = nearest(q, t)
                    behind += Triple((q - on).len, on, t)
                }
            }
            behind.sortBy { it.first }
            while (from < behind.size && behind[from].first <= r) {
                val (d, on, t) = behind[from++]
                if (blocked(q, on)) continue
                val of = (0..2).map { tri[t * 3 + it] }
                return if (of.any { joined[v].get(it) || kin(v, it) }) 0.0 to null else d to bone(of.minBy { (at(it) - on).len })
            }
        }
        return 0.0 to null
    }

    /** Which [depth] search last looked at each triangle. */
    private val seen = IntArray(nt)
    private var stamp = 0

    /** One piece of gear whole, its cut lengths rejoined: a rod (radius [a], length [b]) from its frame's origin along y, a box ([a], [b], [c] along x, y, z) or a ball (radius [a]) centred on it. */
    private class Solid(val kind: Char, val f: Frame, val a: Double, val b: Double, val c: Double, val tone: Tone) {
        fun name() = when (kind) {
            'r' -> "${tone.name.lowercase()} rod r=${mm(a)} l=${mm(b)}"
            'b' -> "${tone.name.lowercase()} box ${mm(a)}x${mm(b)}x${mm(c)}"
            else -> "${tone.name.lowercase()} ball r=${mm(a)}"
        }

        /** How deep [p] is inside it; 0 or less outside. */
        fun deep(p: V): Double {
            val d = p - f.o
            val lx = d dot f.x; val ly = d dot f.y; val lz = d dot f.z
            return when (kind) {
                'r' -> minOf(a - sqrt(lx * lx + lz * lz), ly, b - ly)
                'b' -> minOf(a / 2 - abs(lx), b / 2 - abs(ly), c / 2 - abs(lz))
                else -> a - d.len
            }
        }
    }

    private fun solids(p: Poser): List<Solid> {
        val out = ArrayList<Solid>()
        var i = 0
        val gear = p.gear
        while (i < gear.size) {
            var j = i + 1
            while (j < gear.size && gear[j].piece > 0) j++
            val g = gear[i]; val n = j - i
            out += when (g.mesh) {
                Body.rod -> Solid('r', g.frame, g.sx, g.sy * n, 0.0, g.tone)
                Body.ball -> Solid('o', g.frame, g.sx, 0.0, 0.0, g.tone)
                else -> {
                    // A box is cut along one axis into equal lengths about its middle.
                    val mid = (g.frame.o + gear[j - 1].frame.o) * 0.5
                    val along = if (n == 1) V.ZERO else (gear[i + 1].frame.o - g.frame.o).unit()
                    fun size(axis: V, s: Double) = if (n > 1 && abs(axis dot along) > 0.9) s * n else s
                    Solid('b', g.frame.moved(mid), size(g.frame.x, g.sx), size(g.frame.y, g.sy), size(g.frame.z, g.sz), g.tone)
                }
            }
            i = j
        }
        return out
    }

    /** Poses the mesh as [p] and measures it into [self], [hard], [soft] and [floor]. */
    fun measure(p: Poser) {
        Figure.pose(p, pos, norm)
        plan(); boxed = false
        var deepest = 0.0; var where = ""
        var folded = 0.0; var whereFolded = ""
        folds.clear()
        var low = 0.0; var lowBone = ""
        for (v in 0 until nv) {
            if (-y(v) > low) { low = -y(v); lowBone = bone(v).name }
            val nl = sqrt(sq(norm[v * 3].toDouble()) + sq(norm[v * 3 + 1].toDouble()) + sq(norm[v * 3 + 2].toDouble())).coerceAtLeast(1e-12) / SKIN
            val q = V(x(v) + norm[v * 3] / nl, y(v) + norm[v * 3 + 1] / nl, z(v) + norm[v * 3 + 2] / nl)
            if (!buried(q)) continue
            val (d, who) = depth(v, q)
            if (who == null) continue
            if (who == bone(v) || bone(v) to who in FOLDS || who to bone(v) in FOLDS) {
                folds.merge("${bone(v)} in $who", d, ::maxOf)
                if (d > folded) { folded = d; whereFolded = "${bone(v)} in $who" }
            }
            else if (d > deepest) { deepest = d; where = "${bone(v)} in $who" }
        }
        self = Fault(deepest, where)
        fold = Fault(folded, whereFolded)
        floor = Fault(low, lowBone)

        var h = Fault(); var s = Fault()
        fun note(d: Double, g: Solid, b: Bone) {
            if (g.tone == Tone.PAD) { if (d > s.deep) s = Fault(d, "$b in ${g.name()}") } else if (d > h.deep) h = Fault(d, "$b in ${g.name()}")
        }
        val grips = SIDES.filter { p.closed(it) }
        for (g in solids(p)) {
            // The handle a fist is closed around: a thin rod through the middle of the fist.
            val held = if (g.kind != 'r' || g.a > 0.03) emptyList() else grips.filter { s ->
                val d = p.hand(s) - g.f.o
                val t = (d dot g.f.y).coerceIn(0.0, g.b)
                (d - g.f.y * t).len < 0.03
            }
            for (v in 0 until nv) {
                val d = g.deep(at(v))
                if (d > 0 && held.none { bone(v) == Bone.hand(it) }) note(d, g, bone(v))
            }
            if (g.kind != 'r' || g.a > THIN) continue
            var t = 0.0
            while (t <= g.b) {
                val q = g.f.at(0.0, t, 0.0)
                t += 0.01
                if (grips.any { (p.hand(it) - q).len < 0.07 } || !buried(q)) continue
                // How far in is capped at 5 cm: past that it is through the middle of a part either way.
                var d = 0.2; var b = Bone.PELVIS
                near(q, 0.2) { u, du -> if (du < d) { d = du; b = bone(u) } }
                if (held.none { b == Bone.hand(it) }) note(g.a + min(d, 0.05), g, b)
            }
        }
        hard = h; soft = s
    }

    companion object {
        /** Skin within this far along the surface at rest is one sheet, which may fold onto itself at a joint. */
        const val JOINED = 0.10

        /** Skin this near along the surface is the patch a vertex sits in, which buries nothing. */
        const val OWN = 0.03

        /** How far off the skin the point tested for being inside sits, and how far a buried vertex looks for the skin it is behind. */
        const val SKIN = 0.001
        const val REACH = 0.06
        private val RINGS = doubleArrayOf(0.01, 0.025, REACH)

        /**
         * The parts that share a joint, whose flesh presses together as it folds: a bone and the one it hangs from, the two
         * thighs, a thigh and the belly and chest it folds up onto, and an upper arm and the neck beside it. A part in
         * itself is a fold too: its own skin, bunched at a joint bent far.
         */
        val FOLDS: Set<Pair<Bone, Bone>> = buildSet {
            add(Bone.PELVIS to Bone.WAIST); add(Bone.WAIST to Bone.CHEST); add(Bone.CHEST to Bone.NECK); add(Bone.NECK to Bone.HEAD)
            add(Bone.THIGH_L to Bone.THIGH_R)
            for (s in SIDES) {
                add(Bone.CHEST to Bone.arm(s)); add(Bone.arm(s) to Bone.forearm(s)); add(Bone.forearm(s) to Bone.hand(s)); add(Bone.arm(s) to Bone.NECK)
                add(Bone.PELVIS to Bone.thigh(s)); add(Bone.WAIST to Bone.thigh(s)); add(Bone.CHEST to Bone.thigh(s)); add(Bone.thigh(s) to Bone.shin(s))
                add(Bone.shin(s) to Bone.foot(s)); add(Bone.foot(s) to Bone.toes(s))
            }
        }

        /** A rod no thicker than this can pass between two vertices, so its axis is sampled. */
        const val THIN = 0.02

        private val SKINS = java.util.concurrent.ConcurrentHashMap<String, Skin>()
        private const val PLAN = 0.03
        private const val BOX = 0.05

        fun mm(m: Double) = "%.0f".format(m * 1000)
    }
}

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
