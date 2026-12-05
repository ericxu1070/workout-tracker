package dev.gzclp.tracker.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.food.Classifier
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.food.Nutrition
import dev.gzclp.tracker.food.Prediction
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.log.WaterLogged
import dev.gzclp.tracker.ui.Type.tabular
import java.time.LocalDate
import java.time.OffsetDateTime
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/**
 * What I ate on [day]: one row per meal, however many photos it has, oldest first, with camera and gallery buttons for the next one,
 * and the packaged foods scanned that day, which live only in the log, so they show after a restore that brought no photos back.
 * The water row's pill logs a cup and hands [onUndo] a label and the action that takes it back.
 */
@Composable
fun FoodScreen(
    meals: List<Meal>,
    day: LocalDate,
    today: LocalDate,
    error: String?,
    onDay: (LocalDate) -> Unit,
    onSnap: () -> Unit,
    onUpload: () -> Unit,
    onOpen: (Meal) -> Unit,
    onScan: () -> Unit = {},
    onOpenScan: (FoodEstimate) -> Unit = {},
    onUndo: (String, () -> Unit) -> Unit = { _, _ -> },
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val model = remember(context) { runCatching { AppModel.get(context) }.getOrNull() }
    val storeState = model?.store?.state?.collectAsState()?.value
    var showWaterTracker by rememberSaveable { mutableStateOf(false) }
    if (showWaterTracker && model != null && storeState != null) {
        BackHandler(LocalTabShown.current.value) { showWaterTracker = false }
        WaterScreen(
            state = storeState,
            day = day,
            today = today,
            now = { model.now().toLocalTime() },
            goalMl = model.waterGoalMl(storeState, day),
            cupSizeMl = model.waterCupMl,
            onBack = { showWaterTracker = false },
            // A past day's drink is stamped at this time of day on that date, so it lands on the day being viewed.
            onLogWater = { ml -> model.dispatch { WaterLog.logWater(it, ml, model.now().with(day)) } },
            onClearWater = { id -> model.dispatch { WaterLog.clearWater(id) } },
            onCupSizeChange = model::chooseWaterCup,
            pace = model.waterReminder,
        )
        return
    }
    val currentEstimates = storeState?.confirmedEstimates().orEmpty()
    // Only a tapped or edited estimate is logged (confirmed); the classifier's guesses stay in the meal sheet.
    val shown = meals.filter { it.at.toLocalDate() == day }
    LaunchedEffect(model) { model?.backfillFoodMemory() }

    val list = rememberLazyListState()
    LazyScreenFrame(bottom = {
        BottomBar {
            PillButton("Take photo", onSnap, Modifier.weight(1f), primary = true, icon = Icons.camera)
            PillButton("Choose photo", onUpload, Modifier.weight(1f), icon = Icons.image)
        }
    }, state = list) {
        item(key = "top") { Column {
            Spacer(Modifier.height(52.dp))
            Txt("Food", Type.largeTitle)
            Spacer(Modifier.height(Space.lg))
            Row(verticalAlignment = Alignment.CenterVertically) {
                MiniStep(Icons.chevronLeft, "Day before") { onDay(day.minusDays(1)) }
                Txt(Fmt.day(day, today), Type.headline, Modifier.weight(1f), align = TextAlign.Center)
                MiniStep(Icons.chevronRight, "Day after", enabled = day < today) { onDay(day.plusDays(1)) }
            }
            if (error != null) GroupFooter(error, color = p.red)

            Spacer(Modifier.height(Space.md))
            GroupHeader("Water")
            Group {
                GroupRow(first = true, onClick = { showWaterTracker = true }) {
                    val intake = storeState?.let { WaterLog.totalMlForDay(it, day) } ?: 0
                    val goal = if (model != null && storeState != null) model.waterGoalMl(storeState, day) else WaterLog.DEFAULT_GOAL_ML
                    val frac = if (goal > 0) (intake.toFloat() / goal).coerceIn(0f, 1f) else 0f
                    Canvas(Modifier.size(24.dp)) {
                        val w = 3.dp.toPx()
                        val inset = w / 2
                        val arcSize = androidx.compose.ui.geometry.Size(size.width - w, size.height - w)
                        val tl = androidx.compose.ui.geometry.Offset(inset, inset)
                        drawArc(p.separator, 0f, 360f, false, tl, arcSize, style = Stroke(w))
                        drawArc(p.accent, -90f, 360f * frac, false, tl, arcSize, style = Stroke(w, cap = StrokeCap.Round))
                    }
                    Spacer(Modifier.width(Space.md))
                    val pill: (@Composable () -> Unit)? = if (model == null || storeState == null) null else {
                        {
                            val ml = model.waterCupMl
                            SmallPill("+$ml ml", {
                                model.dispatch { s ->
                                    WaterLog.logWater(s, ml, model.now().with(day)).onEach { e ->
                                        if (e is WaterLogged) onUndo("Logged $ml ml") { model.dispatch { WaterLog.clearWater(e.id) } }
                                    }
                                }
                            }, Modifier.semantics { contentDescription = "Log $ml ml of water" })
                        }
                    }
                    /** Large text needs the row's width for the labels, so the pill goes under them. */
                    val stacked = LocalDensity.current.fontScale > 1.3f
                    Column(Modifier.weight(1f)) {
                        Txt("Water intake", Type.body)
                        Txt("$intake / $goal ml", Type.footnote, color = p.fg2)
                        if (stacked && pill != null) {
                            Spacer(Modifier.height(Space.sm))
                            pill()
                        }
                    }
                    if (!stacked && pill != null) {
                        pill()
                        Spacer(Modifier.width(Space.sm))
                    }
                    Icon(Icons.chevronRight, p.fg3, 20.dp)
                }
            }
            val scans = storeState?.let { st -> FoodLog.scans(st.foodEstimates.values).filter { it.first.toLocalDate() == day } }.orEmpty()
            GroupHeader("Packaged food")
            Group {
                scans.forEachIndexed { i, (t, e) ->
                    GroupRow(first = i == 0, onClick = { onOpenScan(e) }) {
                        Column(Modifier.weight(1f)) {
                            Txt(e.label, Type.body, maxLines = 2)
                            Txt(listOfNotNull(Fmt.time(t), e.brand, "${e.kcalLow} kcal").joinToString(" · "), Type.footnote.tabular(), color = p.fg2, maxLines = 1)
                        }
                        Icon(Icons.chevronRight, p.fg3, 20.dp)
                    }
                }
                GroupRow(first = scans.isEmpty(), onClick = onScan) { Txt("Scan barcode", Type.body, color = p.accent) }
            }
            if (shown.isEmpty()) {
                Spacer(Modifier.height(Space.xxl))
                Txt(if (day == today) "No meals yet today" else "No meals logged", Type.headline)
            } else GroupHeader("${shown.size} ${if (shown.size == 1) "meal" else "meals"}")
        } }
        itemsIndexed(shown, key = { _, m -> m.file.name }) { i, m ->
            TitleAbove(list, "Food")
            GroupSlice(i, shown.size) {
                GroupRow(first = i == 0, onClick = { onOpen(m) }) {
                    MealPhoto(m, 240, Modifier.align(Alignment.Top).size(72.dp).clip(RoundedCornerShape(Radius.md)))
                    Column(Modifier.weight(1f).padding(start = Space.lg)) {
                        // Named once estimated, so the list scans by what was eaten; the time drops to the subtitle.
                        val labels = m.photos.mapNotNull { currentEstimates[it.name]?.label }
                        val count = if (m.photos.size > 1) "${m.photos.size} photos" else null
                        if (labels.isEmpty()) {
                            Txt(Fmt.time(m.at), Type.body.tabular(), maxLines = 1)
                            if (count != null) Txt(count, Type.footnote, color = p.fg2, maxLines = 1)
                        } else {
                            Txt(labels.joinToString(), Type.body, maxLines = 2)
                            val kcal = mealKcal(m, currentEstimates)?.let { "${it.first}–${it.last} kcal" }
                            Txt(listOfNotNull(Fmt.time(m.at), count, kcal).joinToString(" · "), Type.footnote.tabular(), color = p.fg2, maxLines = 1)
                        }
                    }
                    Icon(Icons.chevronRight, p.fg3, 20.dp)
                }
            }
        }
    }
}

/**
 * A meal's photo, decoded with its short side about [shortSide] pixels and cropped to fill [modifier]; with [maxHeight] it spans the
 * full width at its own shape, cropped only where that would stand taller than [maxHeight].
 */
@Composable
fun MealPhoto(meal: Meal, shortSide: Int, modifier: Modifier, maxHeight: Dp? = null) {
    val bmp = remember(meal.file, meal.file.lastModified(), shortSide) { FoodLog.downscale(meal.file, shortSide)?.asImageBitmap() }
    if (bmp == null) Box(modifier.background(LocalPalette.current.fill))
    else Image(
        bmp, "Meal at ${Fmt.time(meal.at)}",
        if (maxHeight == null) modifier else modifier.layout { m, c ->
            val h = minOf(c.maxWidth * bmp.height / bmp.width, maxHeight.roundToPx())
            val pl = m.measure(Constraints.fixed(c.maxWidth, h))
            layout(pl.width, pl.height) { pl.place(0, 0) }
        },
        contentScale = ContentScale.Crop,
    )
}

/** How tall a meal's photo stands in its sheet at most, so a tall one leaves its estimates in sight. */
val MealPhotoMax = 320.dp

/** A typed or stepped [low] and [high] as a range: low at least 0, as black coffee is, and high above it. */
fun editedRange(low: Int, high: Int): Nutrition.KcalRange = low.coerceAtLeast(0).let { Nutrition.KcalRange(it, maxOf(it + 1, high)) }

/** The sum of the confirmed estimates of [meal]'s photos, or null when none is confirmed. */
fun mealKcal(meal: Meal, confirmed: Map<String, FoodEstimate>): IntRange? {
    val ests = meal.photos.mapNotNull { confirmed[it.name] }
    return if (ests.isEmpty()) null else ests.sumOf { it.kcalLow }..ests.sumOf { it.kcalHigh }
}

/**
 * One time for photos picked together: the earliest that can be the meal's (see [FoodLog.feasible]), else [now] with the note that
 * says why the first photo's own time was not used.
 */
fun pickedTime(taken: List<OffsetDateTime?>, now: OffsetDateTime): Pair<OffsetDateTime, String?> {
    val usable = taken.filterNotNull().filter { FoodLog.feasible(it, now) }.minOrNull()
    return if (usable != null) usable to null else now to photoTimeNote(taken.firstOrNull(), now)
}

/** Why a picked photo's own time can't be the meal's, or null when it can. */
fun photoTimeNote(taken: OffsetDateTime?, now: OffsetDateTime): String? = when {
    taken == null -> "This photo does not say when it was taken. Set when you ate it."
    taken.isAfter(now) -> "This photo's time is in the future. Set when you ate it."
    !FoodLog.feasible(taken, now) -> "This photo was taken ${Fmt.date(taken)}, over a week ago. Set when you ate it."
    else -> null
}

/** A meal's photos before they are saved: its day and time, which the user can change, and [onMore] for another photo. */
@Composable
fun AddMealSheet(s: SheetState.AddMeal, onTime: () -> Unit, update: (SheetState) -> Unit, onMore: () -> Unit, onSave: () -> Unit) {
    val today = s.now.toLocalDate()
    val shape = RoundedCornerShape(Radius.lg)
    if (s.photos.size == 1) MealPhoto(Meal(s.photos[0], s.at), 640, Modifier.fillMaxWidth().height(180.dp).clip(shape))
    else Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Space.sm)) {
        s.photos.forEach { MealPhoto(Meal(it, s.at), 360, Modifier.size(135.dp, 180.dp).clip(shape)) }
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        MiniStep(Icons.chevronLeft, "Day before") { update(s.copy(at = s.at.minusDays(1))) }
        Txt(Fmt.day(s.at.toLocalDate(), today), Type.body, Modifier.weight(1f), align = TextAlign.Center)
        MiniStep(Icons.chevronRight, "Day after", enabled = !s.at.plusDays(1).isAfter(s.now)) { update(s.copy(at = s.at.plusDays(1))) }
    }
    PillButton(Fmt.time(s.at), onTime, Modifier.fillMaxWidth(), onSurface = true)
    val future = s.at.isAfter(s.now)
    PillButton("Add another photo", onMore, Modifier.fillMaxWidth(), onSurface = true)
    PillButton(if (future) "Choose an earlier time" else "Save meal", onSave, Modifier.fillMaxWidth(), primary = true, enabled = !future)
}

/**
 * The meal sheet: each photo large with its own top 3 calorie estimates to confirm or edit, paged when the meal has several, and
 * buttons to add a photo; Delete meal and Save meal stay pinned under the scroll, and give way to an open estimate editor's own
 * Cancel and Save. Closed while an edit is open (Back, a drag, the scrim), the sheet keeps the edit, as Save meal would.
 */
@Composable
fun ColumnScope.MealSheet(
    meal: Meal,
    today: LocalDate,
    onDelete: () -> Unit,
    onDone: () -> Unit,
    /** Adds a photo to the meal: from the camera when true, else from the gallery. */
    onAddPhoto: (Boolean, Meal) -> Unit = { _, _ -> },
    onRemovePhoto: (Meal, java.io.File) -> Unit = { _, _ -> },
    /** Guesses for the photo; tests pass their own, since the model does not run off device. */
    classify: (suspend (java.io.File) -> List<Prediction>)? = null,
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val model = remember(context) { runCatching { AppModel.get(context) }.getOrNull() }
    val confirmed = model?.store?.state?.collectAsState()?.value?.confirmedEstimates().orEmpty()
    val n = meal.photos.size
    var editing by remember(meal.at) { mutableStateOf(emptySet<String>()) }
    val onEditing: (java.io.File, Boolean) -> Unit = { photo, on -> editing = if (on) editing + photo.name else editing - photo.name }
    val scroll = rememberScrollState()

    Txt(Fmt.weighInTime(meal.at, today), Type.title2)
    if (n > 1) {
        val kcal = mealKcal(meal, confirmed)?.let { " · ${it.first}–${it.last} kcal" }.orEmpty()
        Txt("$n photos$kcal", Type.subhead.tabular(), color = p.fg2)
    }
    Column(Modifier.weight(1f, fill = false).verticalScroll(scroll), verticalArrangement = Arrangement.spacedBy(Space.lg)) {
        if (n == 1) PhotoEstimates(meal, meal.photos[0], removable = false, onRemovePhoto, classify, onEditing)
        else {
            val pager = rememberPagerState { n }
            val scope = rememberCoroutineScope()
            val page = pager.currentPage.coerceAtMost(n - 1)
            Row(verticalAlignment = Alignment.CenterVertically) {
                MiniStep(Icons.chevronLeft, "Previous photo", enabled = page > 0) { scope.launch { pager.animateScrollToPage(page - 1) } }
                Txt("Photo ${page + 1} of $n", Type.body.tabular(), Modifier.weight(1f), align = TextAlign.Center)
                MiniStep(Icons.chevronRight, "Next photo", enabled = page < n - 1) { scope.launch { pager.animateScrollToPage(page + 1) } }
            }
            HorizontalPager(pager, verticalAlignment = Alignment.Top, pageSpacing = Space.lg, key = { meal.photos[it].name }) { i ->
                Column(verticalArrangement = Arrangement.spacedBy(Space.lg)) { PhotoEstimates(meal, meal.photos[i], removable = true, onRemovePhoto, classify, onEditing) }
            }
        }

        Spacer(Modifier.height(Space.md))
        Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
            PillButton("Take photo", { onAddPhoto(true, meal) }, Modifier.weight(1f), onSurface = true)
            PillButton("Choose photo", { onAddPhoto(false, meal) }, Modifier.weight(1f), onSurface = true)
        }
    }
    if (editing.isEmpty()) {
        Hairline(Modifier.graphicsLayer { alpha = if (scroll.canScrollForward) 1f else 0f })
        Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
            PillButton("Delete meal", onDelete, Modifier.weight(1f), onSurface = true, danger = true)
            PillButton("Save meal", onDone, Modifier.weight(1f), primary = true)
        }
    }
}

/**
 * One photo of [meal] with its own estimates; [removable] offers to remove it from the meal. [onEditing] hears when its estimate
 * editor opens and closes; an edit with changes still open when it leaves the screen is saved.
 */
@Composable
private fun PhotoEstimates(
    meal: Meal,
    photo: java.io.File,
    removable: Boolean,
    onRemovePhoto: (Meal, java.io.File) -> Unit,
    classify: (suspend (java.io.File) -> List<Prediction>)?,
    onEditing: (java.io.File, Boolean) -> Unit,
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val model = remember(context) { runCatching { AppModel.get(context) }.getOrNull() }
    val storeState = model?.store?.state?.collectAsState()?.value
    val dispatchEstimate: (FoodEstimate) -> Unit = { est -> model?.confirmFood(photo, est) }
    val currentEst = storeState?.confirmedEstimates()?.get(photo.name)

    var suggestions by remember(photo.name) { mutableStateOf<List<Prediction>>(emptyList()) }
    var editing by remember(photo.name) { mutableStateOf(false) }
    var editLabel by remember(currentEst) { mutableStateOf(currentEst?.label ?: "") }
    var editLow by remember(currentEst) { mutableStateOf(currentEst?.kcalLow ?: 500) }
    var editHigh by remember(currentEst) { mutableStateOf(currentEst?.kcalHigh ?: 700) }
    var opened by remember(photo.name) { mutableStateOf(Triple("", 0, 0)) }
    fun edit(label: String, low: Int, high: Int) {
        editLabel = label; editLow = low; editHigh = high
        opened = Triple(label, low, high)
        editing = true
    }
    fun save() {
        val r = editedRange(editLow, editHigh)
        dispatchEstimate(FoodEstimate(photo.name, editLabel.trim().ifEmpty { "Meal" }, r.low, r.high, confirmed = true))
        editing = false
    }
    LaunchedEffect(editing) { onEditing(photo, editing) }
    val keep by rememberUpdatedState {
        if (editing && Triple(editLabel, editLow, editHigh) != opened) save()
        onEditing(photo, false)
    }
    DisposableEffect(photo.name) { onDispose { keep() } }

    LaunchedEffect(photo.name) {
        suggestions = classify?.invoke(photo) ?: model?.let { Classifier.guesses(context, photo, it.foodMemory) } ?: Classifier.classify(context, photo, topK = 3)
    }

    MealPhoto(Meal(photo, meal.at), FoodLog.SHORT_SIDE, Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.lg)), maxHeight = MealPhotoMax)
    if (editing) {
        Txt("Edit estimate", Type.headline)
        Spacer(Modifier.height(Space.sm))
        // As NumberField does: re-asks as the keyboard slides up, so the field ends above it, not under it.
        val bring = remember { BringIntoViewRequester() }
        var labelFocused by remember { mutableStateOf(false) }
        val ime = if (labelFocused) WindowInsets.ime.getBottom(LocalDensity.current) else 0
        LaunchedEffect(labelFocused, ime) { if (labelFocused) bring.bringIntoView() }
        BasicTextField(
            value = editLabel,
            onValueChange = { editLabel = it },
            textStyle = Type.body.copy(color = p.fg),
            modifier = Modifier
                .bringIntoViewRequester(bring)
                .onFocusChanged { labelFocused = it.isFocused }
                .fillMaxWidth()
                .background(p.fill, RoundedCornerShape(Radius.md))
                .padding(Space.md),
            singleLine = true,
            decorationBox = { innerTextField ->
                if (editLabel.isEmpty()) Txt("Food name", Type.body, color = p.fg3)
                innerTextField()
            }
        )
        Spacer(Modifier.height(Space.sm))
        // One full-width row each: two big steppers side by side do not fit half a sheet, which hid their plus buttons.
        Group {
            KcalRow("Low", editLow, first = true, onSet = { editLow = it }, onMinus = { editLow = (editLow - 25).coerceAtLeast(0) }) {
                editLow += 25
                if (editHigh <= editLow) editHigh = editLow + 1
            }
            KcalRow("High", editHigh, first = false, onSet = { editHigh = it }, onMinus = { if (editHigh - 25 > editLow) editHigh -= 25 }) { editHigh += 25 }
        }
        Spacer(Modifier.height(Space.sm))
        Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
            PillButton("Cancel", { editing = false }, Modifier.weight(1f), onSurface = true)
            PillButton("Save estimate", ::save, Modifier.weight(1f), primary = true)
        }
    } else {
        if (currentEst != null) {
            GroupHeader("Confirmed estimate")
            Group {
                GroupRow(first = true) {
                    Column(Modifier.weight(1f)) {
                        Txt(currentEst.label, Type.headline)
                        Txt("${currentEst.kcalLow}–${currentEst.kcalHigh} kcal", Type.subhead, color = p.fg2)
                    }
                    SmallPill("Edit", { edit(currentEst.label, currentEst.kcalLow, currentEst.kcalHigh) })
                }
            }
            Spacer(Modifier.height(Space.sm))
        }

        val showSuggestions = suggestions
        if (showSuggestions.isNotEmpty()) GroupHeader(if (currentEst != null) "Other suggestions" else "Top estimates")
        if (showSuggestions.isNotEmpty() || currentEst == null) Group {
            showSuggestions.forEachIndexed { idx, pred ->
                GroupRow(first = idx == 0, onClick = {
                    dispatchEstimate(pred.toEstimate(photo.name))
                }) {
                    Column(Modifier.weight(1f)) {
                        Txt(pred.label, Type.body)
                        Txt(listOfNotNull(pred.why, pred.kcalRange.formatted).joinToString(" · "), Type.caption, color = p.fg2)
                    }
                    if (currentEst?.label == pred.label) {
                        Icon(Icons.check, p.accent, 18.dp)
                    } else {
                        Icon(Icons.chevronRight, p.fg3, 16.dp)
                    }
                }
            }
            if (currentEst == null) GroupRow(first = showSuggestions.isEmpty(), onClick = {
                val initial = showSuggestions.firstOrNull()
                edit(initial?.label ?: "", initial?.kcalRange?.low ?: 500, initial?.kcalRange?.high ?: 700)
            }) { Txt("Custom estimate", Type.body, color = p.accent) }
        }
        if (removable) {
            Spacer(Modifier.height(Space.lg))
            Group { GroupRow(first = true, onClick = { onRemovePhoto(meal, photo) }) { Txt("Remove photo", Type.body, color = p.red) } }
        }
    }
}

/** A calorie bound in a [Group]: minus and plus step it by 25, and a tap on the number types it (Save keeps them a range: see [editedRange]). */
@Composable
private fun KcalRow(label: String, kcal: Int, first: Boolean, onSet: (Int) -> Unit, onMinus: () -> Unit, onPlus: () -> Unit) {
    GroupRow(first) {
        Column(Modifier.weight(1f)) {
            Txt(label, Type.body, maxLines = 1)
            Txt("kcal", Type.footnote, color = LocalPalette.current.fg2, maxLines = 1)
        }
        MiniStep(Icons.minus, "Decrease $label") { onMinus() }
        NumberField(
            if (kcal == 0) "" else kcal.toString(), { onSet(it.filter(Char::isDigit).take(4).toIntOrNull() ?: 0) },
            modifier = Modifier.padding(horizontal = Space.sm), width = 80.dp, label = "$label kcal",
        )
        MiniStep(Icons.plus, "Increase $label") { onPlus() }
    }
}

/** Unconfirmed guesses an earlier build logged are not the user's answer, so they never show. */
private fun dev.gzclp.tracker.log.AppState.confirmedEstimates(): Map<String, FoodEstimate> = foodEstimates.filterValues { it.confirmed }

/** [n] servings as the stepper shows them: whole, or with one decimal. */
fun servingsText(n: Double): String = if (n % 1.0 == 0.0) "${n.toInt()}" else "%.1f".format(java.util.Locale.US, n)

/** Where a product's numbers come from, beside its brand: Open Food Facts' data is under the ODbL, which asks for the credit. */
private fun source(brand: String?) = listOfNotNull(brand, "Open Food Facts").joinToString(" · ")

/** A barcode scan: what leaves the phone (once), the lookup, the product with a servings stepper, or why there is none. */
@Composable
fun ScanSheet(s: SheetState.Scan, update: (SheetState) -> Unit, onDismiss: () -> Unit, onConfirm: (SheetState) -> Unit, onScan: () -> Unit, onPhoto: () -> Unit) {
    when (val st = s.stage) {
        ScanStage.Notice -> {
            SheetTitle("Before you scan", "To find the product, the app sends its barcode, and nothing else, to Open Food Facts.")
            CancelOr("Scan barcode", onDismiss, onAction = onScan)
        }
        is ScanStage.Looking -> {
            SheetTitle("Looking up barcode", "Asking Open Food Facts about ${st.barcode}.")
            PillButton("Cancel", onDismiss, Modifier.fillMaxWidth(), onSurface = true)
        }
        is ScanStage.Found -> {
            val pr = st.product
            SheetTitle(pr.name, source(pr.brand))
            val per = if (pr.serving == "1 serving") "serving" else pr.serving
            Txt("${pr.kcal} kcal per $per", Type.body.tabular(), color = LocalPalette.current.fg2)
            Stepper(
                servingsText(st.servings), { update(s.copy(stage = st.copy(servings = (st.servings - 0.5).coerceAtLeast(0.5)))) },
                { update(s.copy(stage = st.copy(servings = (st.servings + 0.5).coerceAtMost(20.0)))) },
                unit = if (st.servings == 1.0) "serving" else "servings", label = "servings",
            )
            PillButton("Add ${(pr.kcal * st.servings).roundToInt()} kcal", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
        }
        is ScanStage.Problem -> {
            SheetTitle(st.title, st.message)
            Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
                PillButton("Take photo", onPhoto, Modifier.weight(1f), onSurface = true)
                PillButton("Scan again", onScan, Modifier.weight(1f), primary = true)
            }
        }
    }
}

/** A scanned food already logged: what, how much and when, with Remove, which asks first. */
@Composable
fun ScannedSheet(s: SheetState.Scanned, update: (SheetState) -> Unit, onDismiss: () -> Unit, onConfirm: (SheetState) -> Unit) {
    val e = s.est
    if (s.remove) {
        SheetTitle("Remove this food?", "It comes off this day's food. Scan it again to add it back.")
        CancelOr("Remove food", { update(s.copy(remove = false)) }, destructive = true) { onConfirm(s) }
        return
    }
    val p = LocalPalette.current
    SheetTitle(e.label, source(e.brand))
    Group {
        listOfNotNull(
            "Calories" to "${e.kcalLow} kcal",
            e.servings?.let { "Servings" to servingsText(it) },
            FoodLog.scanTime(e.meal)?.let { "Time" to Fmt.time(it) },
            e.barcode?.let { "Barcode" to it },
        ).forEachIndexed { i, (label, value) ->
            GroupRow(first = i == 0) {
                Txt(label, Type.body, Modifier.weight(1f))
                Txt(value, Type.body.tabular(), color = p.fg2)
            }
        }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
        PillButton("Remove food", { update(s.copy(remove = true)) }, Modifier.weight(1f), onSurface = true, danger = true)
        PillButton("Done", onDismiss, Modifier.weight(1f), primary = true)
    }
}
