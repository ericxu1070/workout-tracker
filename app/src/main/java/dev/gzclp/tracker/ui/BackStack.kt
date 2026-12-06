package dev.gzclp.tracker.ui

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.snap
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.sin
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.toSize
import kotlinx.coroutines.delay
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.SeekableTransitionState
import androidx.compose.animation.core.rememberTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * Pushed screens over the tabs. A push slides in from the trailing edge and a pop slides back out, as on iOS, the screen
 * underneath staying put. The system Back swipe drives the pop: the screen follows the finger onto [backTo], letting go
 * finishes it with [onBack], and a cancelled swipe puts it back. [canPop] says whether Back pops a screen at all. A push
 * a library row armed ([Zoom]) is the one exception: that page grows out of its row and shrinks back into it.
 */
/**
 * The [BackStack]'s shared-element scope and the pushed screen's own transition, for an element that moves between two screens.
 * The scope is null on a screen still leaving from an interrupted transition: its elements have nowhere to land, and the same
 * key leaving from two screens at once lays itself out again on every pass until the next transition ends.
 */
@OptIn(ExperimentalSharedTransitionApi::class)
val LocalSharedScope = compositionLocalOf<SharedTransitionScope?> { null }
val LocalRouteScope = compositionLocalOf<AnimatedVisibilityScope?> { null }

@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun <T> BackStack(
    route: T,
    depth: (T) -> Int,
    canPop: () -> Boolean,
    backTo: () -> T,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable (T) -> Unit,
) {
    val routes = remember { SeekableTransitionState(route) }
    val zoom = remember { Zoom() }
    var swiping by zoom::swiping
    val motion = LocalMotion.current
    val whoosh = Effect.Whoosh in motion
    // The page a tapped row armed is this push's; a push that no row armed, to that page's depth or under it, means it has gone.
    remember(route) {
        val armed = zoom.armed
        if (depth(route) > depth(routes.currentState)) {
            if (armed != null) { zoom.page = route; zoom.key = armed }
            else if (zoom.page != null && depth(route) <= @Suppress("UNCHECKED_CAST") depth(zoom.page as T)) zoom.page = null
        }
    }
    // An arm no push claimed by now never will be.
    if (zoom.armed != null) SideEffect { zoom.armed = null }
    /** Whether [a] to [b] is the zoomed page leaving for the tabs under it, or rising from them. */
    fun zooms(a: T, b: T): Boolean {
        @Suppress("UNCHECKED_CAST") val page = zoom.page as T? ?: return false
        return a == page && depth(b) < depth(page) || b == page && depth(a) < depth(page)
    }
    LaunchedEffect(route) {
        // Loaded: a screen popped by a tap or Back lands on the one under it, and the landing ripples out from the middle, or from the row a zoomed page shrinks into.
        if (whoosh && !swiping && depth(route) < depth(routes.currentState)) {
            val row = zooms(routes.currentState, route)
            launch {
                delay(DROP_LAND_MS)
                val w = motion.window
                motion.ripples?.drop(zoom.takeIf { row }?.landing() ?: Offset(w.width / 2f, w.height / 2f), 0.5f)
                motion.feel?.land(0.4f)
            }
        } else if (whoosh && depth(route) > depth(routes.currentState)) motion.feel?.lift()
        routes.animateTo(route)
        swiping = false
    }
    val saved = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    val held = androidx.compose.runtime.saveable.rememberSaveable { HashMap<String, Int>() }
    remember(route) { forgetLeft(saved, held, route.toString(), depth(route)) }
    val resolver = LocalContext.current.contentResolver
    // With Remove animations on, a zoomed page holds still under a swipe and simply goes when it is let go.
    PopHandler(canPop, { swiping = true }, { swiping = false }, routes, backTo, onBack) { a, b -> zooms(a, b) && !animatorsEnabled(resolver) }
    SharedTransitionLayout(modifier.onPlaced { zoom.root = it }) {
        val nav = rememberTransition(routes, label = "route")
        nav.AnimatedContent(
            transitionSpec = {
                val push = depth(targetState) > depth(initialState)
                val ease = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)
                when {
                    // The zoomed page does all of its own moving (below); the tabs hold still under it.
                    zooms(initialState, targetState) -> EnterTransition.None togetherWith ExitTransition.KeepUntilTransitionsFinished
                    swiping -> EnterTransition.None togetherWith slideOutHorizontally(swipeTween()) { it }
                    // Loaded: the pushed screen whooshes up from the tap toward the viewer, and drops back onto the screen under it.
                    whoosh && push -> scaleIn(riseSpring(), 0.4f, Motion.pivot(motion.tap, Offset.Zero, motion.window.toSize())) + fadeIn(tween(150)) togetherWith fadeOut(tween(200))
                    whoosh -> fadeIn(tween(200)) togetherWith scaleOut(DropScale, 0.86f) + fadeOut(tween(150, easing = ExitEase))
                    push -> slideInHorizontally(tween(300, easing = ease)) { it } togetherWith fadeOut(tween(200))
                    else -> fadeIn(tween(200)) togetherWith slideOutHorizontally(tween(200, easing = ease)) { it }
                }.apply { targetContentZIndex = if (push) 1f else -1f }
            },
        ) { s ->
            val scope = this
            val zoomed = zoom.page == s
            // 0 on its row, 1 filling the screen: linear in a swipe's progress, like the slide, and the no-bounce spring otherwise.
            val p = transition.animateFloat({ if (zooms(nav.currentState, nav.targetState)) if (swiping) swipeTween() else zoomSpring() else snap() }, "zoom") {
                if (it == EnterExitState.Visible) 1f else 0f
            }
            // Once its way back is over the page is still composed for a frame: kept on its row, unseen, not drawn whole again.
            val on = { zooms(nav.currentState, nav.targetState) || nav.currentState == nav.targetState && s != nav.targetState }
            val grown = remember(zoomed, p) { if (zoomed) { { if (on()) p.value else 1f } } else null }
            Box(if (!zoomed) Modifier else Modifier.zoomFrom(zoom, on, { p.value }, whoosh)) {
                CompositionLocalProvider(
                    LocalSharedScope provides this@SharedTransitionLayout.takeIf { nav.currentState == nav.targetState || s == nav.currentState || s == nav.targetState },
                    LocalRouteScope provides scope, LocalZoom provides zoom, LocalZoomGrown provides grown,
                ) { saved.SaveableStateProvider(s.toString()) { content(s) } }
            }
        }
    }
}

/**
 * Each screen keeps what it saves (its scroll, a search) while one is pushed over it, and comes back as it was left: the
 * screen is gone from the composition meanwhile. Going to [key] at [depth] forgets every other screen [held] at that depth
 * or deeper, which was popped or replaced, so opening it again starts fresh. Screens are told apart by their `toString`.
 */
internal fun forgetLeft(saved: androidx.compose.runtime.saveable.SaveableStateHolder, held: MutableMap<String, Int>, key: String, depth: Int) {
    held.entries.removeAll { (k, d) -> (k != key && d >= depth).also { if (it) saved.removeState(k) } }
    held[key] = depth
}

/**
 * The library rows a push can grow out of, as on iOS's zoom. A row marks itself a [zoomSource] and [arm]s its key as it is
 * tapped; the next push claims it, and that page grows out of the row, and on its way back to the tabs shrinks into the row
 * with the same key wherever that row is by then.
 */
class Zoom {
    internal val sources = HashMap<Any, LayoutCoordinates>()
    internal var armed: Any? by mutableStateOf(null)
    internal var key: Any? = null
    internal var page: Any? = null
    internal var root: LayoutCoordinates? = null

    /** Set before a swipe's first frame, so its pop is linear in the finger's progress rather than eased in time. */
    var swiping by mutableStateOf(false)

    /** The row [key] was tapped: the push it makes grows out of it. */
    fun arm(key: Any) { armed = key }

    /** Where the zoomed page's row is in the [BackStack], or null when it is not on screen (scrolled away, or filtered out). */
    internal fun row(): Rect? {
        val r = root?.takeIf { it.isAttached } ?: return null
        val c = key?.let(sources::get)?.takeIf { it.isAttached } ?: return null
        return r.localBoundingBoxOf(c, clipBounds = false).takeIf { !it.isEmpty && it.overlaps(Rect(Offset.Zero, r.size.toSize())) }
    }

    /** The middle of the row, in the window: where a Loaded landing ripples from. */
    internal fun landing(): Offset? = row()?.let { root?.localToWindow(it.center) }
}

/** A swiped pop's pace: linear, so what moves stays with the finger. */
fun <T> swipeTween() = tween<T>(300, easing = LinearEasing)

/** The [BackStack]'s [Zoom], for a row to arm. */
val LocalZoom = staticCompositionLocalOf<Zoom?> { null }

/** How far the page it is read in has grown out of its row, 0 on the row to 1 whole; null on a page that did not grow out of one. */
val LocalZoomGrown = staticCompositionLocalOf<(() -> Float)?> { null }

/** Marks a row a zoomed page can grow out of and shrink back into, by [key]. */
@Composable
fun Modifier.zoomSource(key: Any): Modifier {
    val zoom = LocalZoom.current ?: return this
    val at = remember { arrayOfNulls<LayoutCoordinates>(1) }
    // Scrolled away, a row has no place to shrink into.
    DisposableEffect(zoom, key) { onDispose { at[0]?.let { zoom.sources.remove(key, it) } } }
    return onPlaced { at[0] = it; zoom.sources[key] = it }
}

/** A zoomed page at [p]: its frame, a rounded rectangle [corner] round, between its row and the [whole] screen, its content scaled to the frame's width from its top. */
internal class ZoomFrame(val frame: Rect, val scale: Float, val corner: Float)

internal fun zoomFrame(p: Float, row: Rect, whole: Rect, corner: Float): ZoomFrame {
    val f = lerp(row, whole, p)
    return ZoomFrame(f, f.width / whole.width, corner * (1f - p))
}

/** The page fades in over the first part of its rise, and out over the last of its return, so the row shows until it is covered. */
internal fun zoomAlpha(p: Float) = (p / 0.3f).coerceIn(0f, 1f)

/**
 * A zoomed page's title, which has no place in its row: it goes from 0.7 to 0.4, before the page itself fades from 0.3
 * ([zoomAlpha]), so the row shows through with its own name the only one, not a second, larger one fading over it.
 */
internal fun zoomTitleAlpha(p: Float) = ((p - 0.4f) / 0.3f).coerceIn(0f, 1f)

/** With its row out of sight, the page shrinks a little toward the middle of the screen as it fades. */
internal fun zoomFallback(whole: Rect) = Rect(
    whole.left + whole.width * 0.075f, whole.top + whole.height * 0.075f, whole.right - whole.width * 0.075f, whole.bottom - whole.height * 0.075f,
)

/** The tabs dim under a rising page, as much as under a sheet. */
private const val ZOOM_SCRIM = 0.2f

/** The page's frame in its own, unscaled space: [height] tall, rounded [corner]. */
private class FrameShape(val height: Float, val corner: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density) =
        Outline.Rounded(RoundRect(0f, 0f, size.width, height, CornerRadius(corner)))
}

/** Grows this page out of [zoom]'s row as [p] goes 0 to 1 while [on]; in Loaded ([lift]) it casts a soft shadow while it floats. */
private fun Modifier.zoomFrom(zoom: Zoom, on: () -> Boolean, p: () -> Float, lift: Boolean): Modifier =
    drawBehind { if (on()) drawRect(Color.Black, alpha = ZOOM_SCRIM * p()) }.graphicsLayer {
        if (!on()) return@graphicsLayer
        val whole = Rect(Offset.Zero, size)
        val t = p()
        val z = zoomFrame(t, zoom.row() ?: zoomFallback(whole), whole, Radius.lg.toPx())
        transformOrigin = TransformOrigin(0f, 0f)
        scaleX = z.scale
        scaleY = z.scale
        translationX = z.frame.left
        translationY = z.frame.top
        shape = FrameShape(z.frame.height / z.scale, z.corner / z.scale)
        clip = true
        alpha = zoomAlpha(t)
        if (lift) shadowElevation = 24.dp.toPx() * sin(PI.toFloat() * t)
    }

/** The swipe's handler, in its own scope: [canPop] reads the app's state, and a change to it should recompose only this. */
@Composable
private fun <T> PopHandler(
    canPop: () -> Boolean, onSwipe: () -> Unit, onCancel: () -> Unit,
    routes: SeekableTransitionState<T>, backTo: () -> T, onBack: () -> Unit, still: (T, T) -> Boolean,
) {
    val scope = rememberCoroutineScope()
    PredictiveBackHandler(canPop()) { progress ->
        val from = routes.currentState
        val to = backTo()
        val hold = still(from, to)
        try {
            progress.collect {
                if (hold) return@collect
                onSwipe()
                routes.seekTo(it.progress, to)
            }
        } catch (e: CancellationException) {
            // The system has already eased the swipe's progress back to 0, so this only settles it. Animating to [from] here
            // would replay the pair as a push. This coroutine is cancelled, so it runs in the screen's own scope.
            scope.launch {
                routes.snapTo(from)
                onCancel()
            }
            throw e
        }
        onBack()
    }
}
