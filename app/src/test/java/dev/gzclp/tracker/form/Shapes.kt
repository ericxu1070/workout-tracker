package dev.gzclp.tracker.form

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** A simple solid for a concept figure: its [mesh] and the test of what lies inside it, both in its own coordinates. */
class Shape(val mesh: Mesh, val solid: Solid) {
    /** This shape placed by [f]: its x, y and z along [f]'s axes from [f]'s origin. */
    fun at(f: Frame): Shape {
        val pos = FloatArray(mesh.pos.size)
        val norm = FloatArray(mesh.norm.size)
        for (i in 0 until mesh.verts) {
            val p = f.at(mesh.pos[i * 3].toDouble(), mesh.pos[i * 3 + 1].toDouble(), mesh.pos[i * 3 + 2].toDouble())
            val n = f.dir(mesh.norm[i * 3].toDouble(), mesh.norm[i * 3 + 1].toDouble(), mesh.norm[i * 3 + 2].toDouble())
            pos[i * 3] = p.x.toFloat(); pos[i * 3 + 1] = p.y.toFloat(); pos[i * 3 + 2] = p.z.toFloat()
            norm[i * 3] = n.x.toFloat(); norm[i * 3 + 1] = n.y.toFloat(); norm[i * 3 + 2] = n.z.toFloat()
        }
        val o = f.o; val fx = f.x; val fy = f.y; val fz = f.z
        return Shape(Mesh(pos, norm, mesh.tri)) { x, y, z ->
            val dx = x - o.x; val dy = y - o.y; val dz = z - o.z
            solid.inside(dx * fx.x + dy * fx.y + dz * fx.z, dx * fy.x + dy * fy.y + dz * fy.z, dx * fz.x + dy * fz.y + dz * fz.z)
        }
    }

    fun at(x: Double = 0.0, y: Double = 0.0, z: Double = 0.0) = at(Frame.WORLD.moved(V(x, y, z)))

    /** Laid along [to] from [from]: its y axis runs that way, its front as near [front] as that allows. */
    fun along(from: V, to: V, front: V = V.FWD) = at(Frame.along(from, to - from, front, V.UP))
}

/**
 * A shape turned about its y axis through [rings] (bottom to top), closed by a point [base] below the first and [tip] above
 * the last. Its vertices are laid out as [loft]'s are, so [Mesh.profile] tells what is inside it.
 */
fun turned(sides: Int, base: Double, tip: Double, rings: List<Ring>): Shape {
    val pos = ArrayList<Float>()
    val tri = ArrayList<Short>()
    fun v(x: Double, y: Double, z: Double) { pos += x.toFloat(); pos += y.toFloat(); pos += z.toFloat() }
    fun t(a: Int, b: Int, c: Int) { tri += a.toShort(); tri += b.toShort(); tri += c.toShort() }
    v(0.0, rings.first().y - base, rings.first().cz)
    for (r in rings) for (k in 0 until sides) { val th = 2 * PI * k / sides; v(r.a * cos(th), r.y, r.cz + r.b * sin(th)) }
    v(0.0, rings.last().y + tip, rings.last().cz)
    val top = pos.size / 3 - 1
    fun at(i: Int, k: Int) = 1 + i * sides + k % sides
    for (k in 0 until sides) t(0, at(0, k), at(0, k + 1))
    for (i in 0 until rings.size - 1) for (k in 0 until sides) {
        t(at(i, k), at(i + 1, k), at(i, k + 1))
        t(at(i, k + 1), at(i + 1, k), at(i + 1, k + 1))
    }
    for (k in 0 until sides) t(top, at(rings.size - 1, k + 1), at(rings.size - 1, k))
    val p = pos.toFloatArray()
    val ts = tri.toShortArray()
    val mesh = Mesh(p, Figure.normals(p, ts), ts)
    return Shape(mesh) { x, y, z -> mesh.profile.inside(x, y, z) }
}

/**
 * [turned] through [rings], its two ends rounded off: a dome [base] deep below the first ring and one [tip] tall above the last.
 */
fun domed(sides: Int, base: Double, tip: Double, rings: List<Ring>): Shape {
    val n = 3
    val all = ArrayList<Ring>()
    val first = rings.first(); val last = rings.last()
    for (k in n - 1 downTo 1) { val f = k * PI / (2 * n); all += Ring(first.y - base * sin(f), first.a * cos(f), first.b * cos(f), first.cz) }
    all += rings
    for (k in 1 until n) { val f = k * PI / (2 * n); all += Ring(last.y + tip * sin(f), last.a * cos(f), last.b * cos(f), last.cz) }
    val left = 1 - sin((n - 1) * PI / (2 * n))
    return turned(sides, base * left, tip * left, all)
}

/** How many rings round off a quarter turn of a shape [r] metres in radius: more on a larger one, whose facets would show. */
private fun steps(r: Double) = when { r < 0.07 -> 3; r < 0.13 -> 4; else -> 6 }
private fun sides(r: Double) = when { r < 0.03 -> 12; r < 0.07 -> 14; r < 0.13 -> 18; else -> 24 }

/** The longest a shape's facets run along it, in metres: a line or a highlight follows its points, so a long facet would hide where either ends. */
private const val FACET = 0.045

/** An ellipsoid centred on its origin: [rx] across, [ry] along y and [rz] deep. With [top], the half above the middle is that tall instead: an egg. */
fun blob(rx: Double, ry: Double, rz: Double = rx, top: Double = ry): Shape {
    val n = steps(max(rx, max(ry, rz)))
    val rings = (-(n - 1) until n).map { k ->
        val f = k * PI / (2 * n)
        Ring((if (k < 0) ry else top) * sin(f), rx * cos(f), rz * cos(f))
    }
    return turned(sides(max(rx, rz)), ry * (1 - sin((n - 1) * PI / (2 * n))), top * (1 - sin((n - 1) * PI / (2 * n))), rings)
}

fun ball(r: Double) = blob(r, r)

/**
 * A capsule along y: a tube from its origin to [len] up it, [r0] in radius at the near end and [r1] at the far end, each end
 * closed by half a ball centred there. [deep] flattens it front to back (1 leaves it round), and [flat] makes the caps that
 * share of a half ball tall: near 0 leaves a tube with blunt ends.
 */
fun pill(len: Double, r0: Double, r1: Double = r0, deep: Double = 1.0, flat: Double = 1.0): Shape {
    val n = steps(max(r0, r1))
    val rings = ArrayList<Ring>()
    for (k in n - 1 downTo 0) { val f = k * PI / (2 * n); rings += Ring(-r0 * flat * sin(f), r0 * cos(f), r0 * deep * cos(f)) }
    val m = kotlin.math.ceil(len / FACET).toInt()
    for (j in 1 until m) { val r = lerp(r0, r1, j.toDouble() / m); rings += Ring(len * j / m, r, r * deep) }
    for (k in 0 until n) { val f = k * PI / (2 * n); rings += Ring(len + r1 * flat * sin(f), r1 * cos(f), r1 * deep * cos(f)) }
    val last = (n - 1) * PI / (2 * n)
    return turned(sides(max(r0, r1)), r0 * flat * (1 - sin(last)), r1 * flat * (1 - sin(last)), rings)
}

/** Collects a mesh's points, each given once however many faces meet at it, and its triangles. */
private class Solder {
    val pos = ArrayList<Float>()
    val norm = ArrayList<Float>()
    val tri = ArrayList<Short>()
    private val at = HashMap<List<Long>, Int>()

    /** The vertex at ([x], [y], [z]) with the normal ([nx], [ny], [nz]): the one already there, or a new one; [crisp] always makes a new one. */
    fun v(x: Double, y: Double, z: Double, nx: Double, ny: Double, nz: Double, crisp: Boolean = false): Int {
        fun make(): Int {
            pos += x.toFloat(); pos += y.toFloat(); pos += z.toFloat(); norm += nx.toFloat(); norm += ny.toFloat(); norm += nz.toFloat()
            return pos.size / 3 - 1
        }
        return if (crisp) make() else at.getOrPut(listOf(Math.round(x * 1e6), Math.round(y * 1e6), Math.round(z * 1e6))) { make() }
    }

    /** A triangle, unless two of its corners are one point. */
    fun t(a: Int, b: Int, c: Int) { if (a != b && b != c && a != c) { tri += a.toShort(); tri += b.toShort(); tri += c.toShort() } }
    fun quad(a: Int, b: Int, c: Int, d: Int) { t(a, b, c); t(a, c, d) }
    fun mesh() = Mesh(pos.toFloatArray(), norm.toFloatArray(), tri.toShortArray())
}

/** Where a face's grid lines fall across a half-size of [h] rounded to [r] at each end: every [FACET] over the flat middle and [steps] to each rounded edge. */
private fun lines(h: Double, r: Double, steps: Int): List<Double> {
    val flat = h - r
    val round = (1..steps).map { flat + r * kotlin.math.tan(it * PI / (4 * steps)) }
    val n = kotlin.math.ceil(2 * flat / FACET).toInt().coerceAtLeast(1)
    return round.reversed().map { -it } + (0..n).map { -flat + 2 * flat * it / n } + round
}

/**
 * A box [hx], [hy] and [hz] in half-size, centred on its origin, its edges and corners rounded to radius [r]. Its faces are
 * cut into a grid no coarser than [FACET], since the viewer sorts and cuts a surface a triangle at a time.
 */
fun block(hx: Double, hy: Double, hz: Double, r: Double, steps: Int = 2): Shape {
    val b = Solder()
    val h = doubleArrayOf(hx, hy, hz)
    fun at(q: DoubleArray): Int {
        val inner = DoubleArray(3) { q[it].coerceIn(-(h[it] - r), h[it] - r) }
        val n = V(q[0] - inner[0], q[1] - inner[1], q[2] - inner[2]).unit()
        return b.v(inner[0] + r * n.x, inner[1] + r * n.y, inner[2] + r * n.z, n.x, n.y, n.z)
    }
    for (axis in 0..2) for (side in intArrayOf(1, -1)) {
        val u = (axis + 1) % 3; val w = (axis + 2) % 3
        val us = lines(h[u], r, steps); val ws = lines(h[w], r, steps)
        fun p(i: Int, j: Int) = at(DoubleArray(3).also { it[axis] = side * h[axis]; it[u] = us[i]; it[w] = ws[j] })
        for (i in 0 until us.size - 1) for (j in 0 until ws.size - 1) {
            if (side > 0) b.quad(p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)) else b.quad(p(i, j), p(i, j + 1), p(i + 1, j + 1), p(i + 1, j))
        }
    }
    return Shape(b.mesh()) { x, y, z ->
        val qx = abs(x) - hx + r; val qy = abs(y) - hy + r; val qz = abs(z) - hz + r
        val out = sqrt(max(qx, 0.0).let { it * it } + max(qy, 0.0).let { it * it } + max(qz, 0.0).let { it * it })
        // A little smaller than the round shape, as its flat facets are, so what is cut against it leaves no gap at them.
        (out + min(max(qx, max(qy, qz)), 0.0) - r) / r + 0.02
    }
}

/**
 * A flat card in the xy plane, [thick] through: a rectangle [hx] in half-width from y = [y0] to [y1] with its corners rounded
 * to radius [r] (half its width makes a pill). Each face and the rim have their own corners, so its edges stay crisp, and
 * each face is a grid no coarser than [FACET].
 */
fun card(hx: Double, y0: Double, y1: Double, r: Double, thick: Double = 0.02, arc: Int = 5): Shape {
    val h = thick / 2
    // Rows across the card from bottom to top: its height, half-width there, and the rim's normal at its right end.
    val rows = ArrayList<DoubleArray>()
    for (k in 0..arc) { val f = k * PI / (2 * arc); rows += doubleArrayOf(y0 + r * (1 - cos(f)), hx - r + r * sin(f), sin(f), -cos(f)) }
    // Finer than a round shape: cards lie close over each other, and the viewer sorts them a triangle at a time.
    val cell = FACET / 1.5
    val n = kotlin.math.ceil((y1 - y0 - 2 * r) / cell).toInt().coerceAtLeast(1)
    for (k in 1 until n) rows += doubleArrayOf(y0 + r + (y1 - y0 - 2 * r) * k / n, hx, 1.0, 0.0)
    for (k in arc downTo 0) { val f = k * PI / (2 * arc); rows += doubleArrayOf(y1 - r * (1 - cos(f)), hx - r + r * sin(f), sin(f), cos(f)) }
    val across = kotlin.math.ceil(2 * hx / cell).toInt().coerceAtLeast(1)
    val b = Solder()
    for (s in intArrayOf(1, -1)) {
        val grid = rows.map { row -> (0..across).map { b.v(-row[1] + 2 * row[1] * it / across, row[0], s * h, 0.0, 0.0, s.toDouble()) } }
        // The two faces' points never meet (they differ in z), and each face's own are shared within it.
        for (i in 0 until grid.size - 1) for (j in 0 until across) {
            if (s > 0) b.quad(grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]) else b.quad(grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1])
        }
    }
    // The rim, round the outline from the bottom up the right side and back down the left, with its own points.
    val loop = rows.map { doubleArrayOf(it[1], it[0], it[2], it[3]) } + rows.reversed().map { doubleArrayOf(-it[1], it[0], -it[2], it[3]) }
    val rim = ArrayList<IntArray>()
    for (p in loop) {
        if (rim.isNotEmpty() && b.pos[rim.last()[0] * 3] == p[0].toFloat() && b.pos[rim.last()[0] * 3 + 1] == p[1].toFloat()) continue
        rim += intArrayOf(b.v(p[0], p[1], h, p[2], p[3], 0.0, crisp = true), b.v(p[0], p[1], -h, p[2], p[3], 0.0, crisp = true))
    }
    if (b.pos[rim.last()[0] * 3] == b.pos[rim[0][0] * 3] && b.pos[rim.last()[0] * 3 + 1] == b.pos[rim[0][0] * 3 + 1]) rim.removeAt(rim.size - 1)
    for (k in rim.indices) { val a = rim[k]; val c = rim[(k + 1) % rim.size]; b.quad(a[0], a[1], c[1], c[0]) }
    val cy = (y0 + y1) / 2; val hy = (y1 - y0) / 2
    return Shape(b.mesh()) { x, y, z ->
        val qx = abs(x) - hx + r; val qy = abs(y - cy) - hy + r
        val flat = sqrt(max(qx, 0.0).let { it * it } + max(qy, 0.0).let { it * it }) + min(max(qx, qy), 0.0) - r
        max(flat, abs(z) - h) / 0.012
    }
}

/** Collects a [Rigid] figure's pieces: each shape is given in its bone's frame. */
class Sketch {
    val pieces = ArrayList<Piece>()

    fun add(bone: Bone, shape: Shape, fist: Boolean? = null) { pieces += Piece(bone, shape.mesh, shape.solid, fist) }

    /** The same shape on the bone [of] gives for each side, as [shape] makes it for that side (L is 1, R is -1). */
    fun both(of: (Int) -> Bone, fist: Boolean? = null, shape: (Int) -> Shape) { for (s in SIDES) add(of(s), shape(s), fist) }
}

fun rigid(name: String, whole: Boolean = false, build: Sketch.() -> Unit) = Rigid(name, Sketch().apply(build).pieces, whole)
