package dev.gzclp.tracker

import android.app.NotificationManager
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.WeightRecord
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.cardio.CardioNotice
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.food.Classifier
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.food.FoodMemory
import dev.gzclp.tracker.food.Lookup
import dev.gzclp.tracker.food.OpenFoodFacts
import dev.gzclp.tracker.food.Product
import dev.gzclp.tracker.food.ScanResult
import dev.gzclp.tracker.food.Scanner
import dev.gzclp.tracker.form.Figure
import dev.gzclp.tracker.food.GalleryExport
import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.health.HealthRecords
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.log.WaterLogged
import dev.gzclp.tracker.log.hasWeighIn
import dev.gzclp.tracker.remind.HabitAlarm
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.WeighIn
import dev.gzclp.tracker.rest.RestAlarm
import dev.gzclp.tracker.sync.Mirror
import dev.gzclp.tracker.ui.Celebrations
import dev.gzclp.tracker.ui.animatorsEnabled
import dev.gzclp.tracker.ui.Fmt
import dev.gzclp.tracker.ui.HealthUi
import dev.gzclp.tracker.ui.Theme
import dev.gzclp.tracker.ui.Palette
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.RestUi
import dev.gzclp.tracker.ui.SyncUi
import dev.gzclp.tracker.ui.restLabel
import java.io.File
import kotlin.concurrent.thread
import kotlin.math.roundToInt
import java.util.UUID
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.runBlocking

/** Process-wide owner of the store, settings and sync; outlives activity recreation. */
class AppModel private constructor(private val context: Context) {
    val prefs = Prefs(context)

    init {
        // Settles the gallery default before anything else writes a pref, so only a fresh install starts with it on.
        prefs.saveToGallery
    }
    val store = Store(File(context.filesDir, Mirror.NAME))
    private val mirror = Mirror(context, prefs)
    /** Meal photos stay in app-private files; [mirror] never sees them. */
    private val food = FoodLog(File(context.filesDir, "food"), GalleryExport(context, prefs))
    /** Where the camera writes a photo before [keepShot] moves it into [pending]. */
    val capture = File(context.cacheDir, "camera/meal.jpg")
    /** Photos taken or picked for a meal not saved yet, numbered in the order they came; on disk, so they outlast the activity. */
    private val pendingDir = File(context.cacheDir, "pending")
    /** The foods confirmed for past photos, by what the photos look like; app-private, never in the log, the backup or the gallery. */
    val foodMemory = FoodMemory(File(context.filesDir, "food-memory.bin"))
    /** Runs the model for [foodMemory] in order, apart from [io], so a backfill never holds up saving a meal. */
    private val memoryIo = Executors.newSingleThreadExecutor()
    private var backfilled = false
    /** Writes the log's copies, restores, and saves meals, in order; a test waits on it to know none is still running. */
    internal val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    var theme by mutableStateOf(prefs.theme)
        private set
    /** Loaded or Performance; Loaded wears Liquid Glass. */
    var loaded by mutableStateOf(prefs.loaded)
        private set
    /** False while the system's Remove animations is on, which turns every Loaded effect off; read again on each resume. */
    var animatorsOn by mutableStateOf(animatorsEnabled(context.contentResolver))
        private set
    fun palette(systemDark: Boolean): Palette = Palettes.resolve(theme, systemDark).withGlass(loaded)
    var restTargets by mutableStateOf(prefs.restTargets())
        private set
    var plates by mutableStateOf(prefs.plates)
        private set
    var showPlates by mutableStateOf(prefs.showPlates)
        private set
    var bodyFemale by mutableStateOf(prefs.bodyFemale)
        private set
    var bodyBuild by mutableStateOf(prefs.bodyBuild)
        private set
    var birthYear by mutableStateOf(prefs.birthYear)
        private set

    init {
        Figure.shape = Figure.body(bodyFemale, bodyBuild)
    }
    var sync by mutableStateOf(syncUi())
        private set
    var notice by mutableStateOf<String?>(null)
    /** Whether the last [restore]'s [notice] says why it failed, rather than what it restored. */
    var restoreFailed by mutableStateOf(false)
        private set
    var notificationsAllowed by mutableStateOf(true)
        private set
    var warmups by mutableStateOf(prefs.warmups)
        private set
    var weighInReminder by mutableStateOf(prefs.weighInReminder)
        private set
    var weighInMinutes by mutableStateOf(prefs.weighInMinutes)
        private set
    var health by mutableStateOf(HealthUi(prefs.healthConnect, null))
        private set
    var meals by mutableStateOf(food.meals())
        private set
    /** Why the last photo was not saved, shown on the Food tab until the next one. */
    var mealError by mutableStateOf<String?>(null)
    /** Set when the weigh-in notification is tapped; the UI opens the log sheet and clears it. */
    var logWeightRequested by mutableStateOf(false)
    /** Set when the cardio notification's Stop is tapped; the UI opens the stop sheet and clears it. */
    var stopCardioRequested by mutableStateOf(false)
    var workoutMode by mutableStateOf(prefs.workoutMode)
        private set
    var stretchRoutine by mutableStateOf(prefs.stretchRoutine)
        private set
    var stretchSound by mutableStateOf(prefs.stretchSound)
        private set
    var stretchHaptics by mutableStateOf(prefs.stretchHaptics)
        private set
    var cardioGoalMin by mutableStateOf(prefs.cardioGoalMin)
        private set
    var autoAdaptWeights by mutableStateOf(prefs.autoAdaptWeights)
        private set
    var mealReminder by mutableStateOf(prefs.mealReminder)
        private set
    var stretchReminder by mutableStateOf(prefs.stretchReminder)
        private set
    var stretchReminderMinutes by mutableStateOf(prefs.stretchReminderMinutes)
        private set
    var waterReminder by mutableStateOf(prefs.waterReminder)
        private set
    var waterGoalOverrideMl by mutableStateOf(prefs.waterGoalOverrideMl)
        private set
    var waterCupMl by mutableStateOf(prefs.waterCupMl)
        private set
    var saveToGallery by mutableStateOf(prefs.saveToGallery)
        private set

    /** Records and streak milestones waiting to play; the last milestone played is kept apart from [prefs]. */
    val celebrations = Celebrations(context.getSharedPreferences("celebrations", Context.MODE_PRIVATE))

    /** Sign-in and the backup; nothing is sent while signed out. A restore replaces the log on [io], as the folder's does. */
    val account = AccountModel(context, store) { text ->
        try {
            io.submit<Int> {
                val n = store.restore(text)
                store.dispatch(now(), Commands::merge)
                mirror.sync(store.bytes())
                n
            }.get()
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        }.also {
            main.post {
                sync = syncUi()
                celebrateStreak()
            }
        }
    }

    init {
        store.dispatch(now(), Commands::merge)
        // Pass the state: scheduling through AppModel.get here would build a second AppModel.
        HabitAlarm.scheduleAll(context, store.state.value)
    }

    fun now(): OffsetDateTime = OffsetDateTime.now().withNano(0)

    fun dispatch(build: (AppState) -> List<Event>) = dispatchAt(now(), build)

    /** As [dispatch], with the lines stamped [at]: an undo puts a line back with the time it first had. */
    fun dispatchAt(at: OffsetDateTime, build: (AppState) -> List<Event>) {
        val before = store.state.value
        val entries = store.dispatch(at, build)
        if (store.state.value.cardioActive != before.cardioActive) CardioNotice.sync(context, store.state.value.cardioActive)
        // Habit predictions learn from each new weigh-in, stretch and drink.
        entries.mapNotNullTo(mutableSetOf()) {
            when (it.event) {
                is BodyWeightLogged -> HabitKind.WEIGH_IN
                is StretchLogged -> HabitKind.STRETCH
                is WaterLogged -> HabitKind.WATER
                else -> null
            }
        }.forEach { HabitAlarm.schedule(context, it, store.state.value) }
        syncLater()
        if (entries.isNotEmpty()) account.backupLater()
        if (prefs.healthConnect && entries.isNotEmpty()) writeHealth(before, entries)
        if (entries.isNotEmpty()) celebrateStreak()
    }

    /** The streak on [today], from the log and the meal photos. */
    fun streak(today: LocalDate = LocalDate.now()) = dev.gzclp.tracker.log.streak(store.state.value, meals.map { it.at }, today)

    /** Queues the streak's milestone if it just reached one; called wherever a log line or a meal is added, and on each open. */
    private fun celebrateStreak() = celebrations.streak(streak())

    /** Best effort: a failed write is shown in Settings and never blocks logging. Not retried. */
    private fun writeHealth(before: AppState, entries: List<Entry>) = io.execute {
        val error = runCatching {
            val w = HealthRecords.of(before, entries)
            if (!w.isEmpty) runBlocking {
                val client = HealthConnectClient.getOrCreate(context)
                if (w.upserts.isNotEmpty()) client.insertRecords(w.upserts)
                if (w.deletedWeights.isNotEmpty()) client.deleteRecords(WeightRecord::class, emptyList(), w.deletedWeights)
                if (w.deletedSessions.isNotEmpty()) client.deleteRecords(ExerciseSessionRecord::class, emptyList(), w.deletedSessions)
            }
        }.exceptionOrNull()
        main.post { if (health.on) health = health.copy(message = error?.let { "Last write failed: ${it.message ?: it.javaClass.simpleName}" }) }
    }

    /** Null when Health Connect can be used, otherwise why not. */
    fun healthUnavailable(): String? = when (HealthConnectClient.getSdkStatus(context)) {
        HealthConnectClient.SDK_AVAILABLE -> null
        HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "Update Health Connect from the Play Store, then turn this on again."
        else -> "Health Connect is not available on this phone."
    }

    fun setHealth(on: Boolean, message: String? = null) {
        prefs.healthConnect = on
        health = HealthUi(on, message)
    }

    /** Turns writing off if Health Connect went away or its access was removed since the last check. */
    private fun checkHealth() {
        if (!prefs.healthConnect) return
        io.execute {
            val reason = healthUnavailable() ?: runCatching {
                runBlocking { HealthConnectClient.getOrCreate(context).permissionController.getGrantedPermissions() }
            }.getOrNull()?.takeUnless { it.containsAll(HealthRecords.PERMISSIONS) }?.let { "Health Connect access was removed, so writing stopped." }
            if (reason != null) main.post { setHealth(false, reason) }
        }
    }

    fun syncLater() {
        io.execute {
            mirror.sync(store.bytes())
            main.post { sync = syncUi() }
        }
    }

    fun refresh() {
        animatorsOn = animatorsEnabled(context.contentResolver)
        notificationsAllowed = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        sync = syncUi()
        syncLater()
        account.refresh()
        checkHealth()
        // Re-posts a cardio notification the user swiped away; Android 14+ allows that for non-service notifications.
        CardioNotice.sync(context, store.state.value.cardioActive)
        celebrateStreak()
    }

    fun chooseTheme(t: Theme) {
        prefs.theme = t
        theme = t
    }

    fun chooseLoaded(on: Boolean) {
        prefs.loaded = on
        loaded = on
    }

    fun setRest(tier: Tier, sec: Int) {
        prefs.setRest(tier, sec)
        restTargets = prefs.restTargets()
    }

    fun chooseWorkoutMode(mode: Int) {
        prefs.workoutMode = mode
        workoutMode = mode
    }

    fun chooseStretchRoutine(id: String) {
        prefs.stretchRoutine = id
        stretchRoutine = id
    }

    fun chooseCardioGoal(minutes: Int) {
        prefs.cardioGoalMin = minutes
        cardioGoalMin = minutes
    }

    fun chooseWarmups(on: Boolean) {
        prefs.warmups = on
        warmups = on
    }

    fun chooseShowPlates(on: Boolean) {
        prefs.showPlates = on
        showPlates = on
    }

    fun chooseBodyFemale(on: Boolean) {
        prefs.bodyFemale = on
        bodyFemale = on
        Figure.shape = Figure.body(bodyFemale, bodyBuild)
    }

    fun chooseBirthYear(year: Int?) {
        prefs.birthYear = year
        birthYear = year
    }

    fun chooseBodyBuild(build: String) {
        prefs.bodyBuild = build
        bodyBuild = build
        Figure.shape = Figure.body(bodyFemale, bodyBuild)
    }

    fun choosePlates(v: Plates) {
        prefs.plates = v
        plates = v
    }

    fun chooseAutoAdaptWeights(on: Boolean) {
        prefs.autoAdaptWeights = on
        autoAdaptWeights = on
    }

    fun chooseMealReminder(on: Boolean) {
        prefs.mealReminder = on
        mealReminder = on
        HabitAlarm.schedule(context, HabitKind.MEAL, store.state.value)
    }

    fun chooseStretchReminder(on: Boolean) {
        prefs.stretchReminder = on
        stretchReminder = on
        HabitAlarm.schedule(context, HabitKind.STRETCH, store.state.value)
    }

    fun chooseStretchSound(on: Boolean) {
        prefs.stretchSound = on
        stretchSound = on
    }

    fun chooseStretchHaptics(on: Boolean) {
        prefs.stretchHaptics = on
        stretchHaptics = on
    }

    fun chooseStretchReminderTime(minutes: Int) {
        prefs.stretchReminderMinutes = minutes
        stretchReminderMinutes = minutes
        HabitAlarm.schedule(context, HabitKind.STRETCH, store.state.value)
    }

    fun chooseWaterReminder(on: Boolean) {
        prefs.waterReminder = on
        waterReminder = on
        HabitAlarm.schedule(context, HabitKind.WATER, store.state.value)
    }

    /** The goal on [day]; follows that day's body weight and activity unless set by hand. */
    fun waterGoalMl(state: AppState, day: LocalDate): Int = WaterLog.goalMl(state, day, waterGoalOverrideMl)

    /** Sets today's goal to [ml]; stepping onto the recommended goal follows it again. */
    fun chooseWaterGoal(ml: Int) {
        val override = ml.takeIf { it != WaterLog.recommendedMl(store.state.value, now().toLocalDate()) }
        prefs.waterGoalOverrideMl = override
        waterGoalOverrideMl = override
    }

    fun chooseWaterCup(ml: Int) {
        prefs.waterCupMl = ml
        waterCupMl = ml
    }

    fun chooseSaveToGallery(on: Boolean) {
        prefs.saveToGallery = on
        saveToGallery = on
    }

    fun chooseWeighInReminder(on: Boolean) {
        prefs.weighInReminder = on
        weighInReminder = on
        WeighIn.schedule(context)
    }

    fun chooseWeighInTime(minutes: Int) {
        prefs.weighInMinutes = minutes
        weighInMinutes = minutes
        WeighIn.schedule(context)
    }

    fun dispatchWeighIn(build: (AppState) -> List<Event>) {
        dispatch(build)
        if (store.state.value.hasWeighIn(java.time.LocalDate.now())) WeighIn.dismiss(context)
    }

    fun setFolder(uri: Uri) {
        prefs.folderUri = uri.toString()
        sync = syncUi()
    }

    fun hasFolder() = prefs.folderUri != null

    /** Reads the mirrored log from [picked], or else the sync folder, and rebuilds local state from it. */
    fun restore(picked: Uri? = null) {
        val before = prefs.folderUri
        picked?.let(::setFolder)
        val uri = prefs.folderUri?.let(Uri::parse) ?: return
        io.execute {
            var failed = false
            val msg = try {
                val text = mirror.read(uri) ?: error("No ${Mirror.NAME} in that folder")
                val n = store.restore(text)
                store.dispatch(now(), Commands::merge)
                mirror.sync(store.bytes())
                "Restored $n log entries"
            } catch (e: Exception) {
                // A folder picked to read from becomes the sync folder only once its log is here, so Restore can ask for another.
                if (picked != null) prefs.folderUri = before
                failed = true
                e.message ?: "Restore failed"
            }
            main.post {
                notice = msg
                restoreFailed = failed
                sync = syncUi()
                celebrateStreak()
            }
        }
    }

    /** The photos waiting to be saved as one meal, oldest first. */
    fun pending(): List<File> = pendingDir.listFiles().orEmpty().filter { pendingNumber(it) > 0 }.sortedBy(::pendingNumber)

    private fun pendingNumber(f: File) = f.name.removeSuffix(".jpg").toIntOrNull() ?: 0

    private fun nextPending(): File {
        pendingDir.mkdirs()
        return File(pendingDir, "${(pending().maxOfOrNull(::pendingNumber) ?: 0) + 1}.jpg")
    }

    /** Starts a new meal's photos, dropping any an add sheet closed without saving left behind. */
    fun clearPending() {
        pendingDir.deleteRecursively()
    }

    /** Moves the shot the camera just wrote to [capture] into [pending], and returns them all. */
    fun keepShot(): List<File> {
        capture.renameTo(nextPending())
        return pending()
    }

    /** Saves [photos] as one meal at [at]. */
    fun addMeal(photos: List<File>, at: OffsetDateTime) = saveMeals(photos) { food.add(it, at) }

    /** Adds [photos] to [meal]. */
    fun addPhotos(meal: Meal, photos: List<File>) = saveMeals(photos) { it.forEach { p -> food.addPhoto(meal, p) } }

    /**
     * Moves [photos] out of [pending] into a folder of their own before [save] is queued, so starting the next meal, which clears
     * [pending], cannot delete them before they are saved.
     */
    private fun saveMeals(photos: List<File>, save: (List<File>) -> Unit) {
        val dir = File(context.cacheDir, "saving/${UUID.randomUUID()}").apply { mkdirs() }
        val mine = photos.mapIndexed { i, f -> File(dir, "${i + 1}.jpg").takeIf { f.renameTo(it) } ?: f }
        io.execute {
            val error = runCatching { save(mine) }.exceptionOrNull()
            dir.deleteRecursively()
            main.post {
                meals = food.meals()
                mealError = error?.let { "Meal not saved: ${it.message ?: it.javaClass.simpleName}" }
                celebrateStreak()
                HabitAlarm.schedule(context, HabitKind.MEAL, store.state.value)
            }
        }
    }

    /** Copies the picked photos at [uris] into [pending], then hands [done] each new one with its capture time (null when it has none). */
    fun importPhotos(uris: List<Uri>, done: (List<Pair<File, OffsetDateTime?>>) -> Unit) {
        io.execute {
            val picked = runCatching {
                uris.map { uri ->
                    val f = nextPending()
                    val input = context.contentResolver.openInputStream(uri) ?: error("Could not open the photo")
                    input.use { i -> f.outputStream().use { i.copyTo(it) } }
                    f to FoodLog.takenAt(f, ZoneId.systemDefault())
                }
            }
            main.post { picked.fold(done) { mealError = "Photo not added: ${it.message ?: it.javaClass.simpleName}" } }
        }
    }

    fun deleteMeal(meal: Meal) {
        food.delete(meal)
        forgetEstimates(meal.photos)
        forgetFoods(meal.photos)
        meals = food.meals()
    }

    /** Deletes one photo of [meal], with its gallery copy and its estimate. */
    fun removePhoto(meal: Meal, photo: File) {
        food.removePhoto(meal, photo)
        forgetEstimates(listOf(photo))
        forgetFoods(listOf(photo))
        meals = food.meals()
    }

    /** Opens the barcode scanner; tests replace it, since Play services does not run off a phone. */
    var scanner: (Context, (ScanResult) -> Unit) -> Unit = Scanner::scan
    /** Looks a barcode up, blocking; tests replace it so no test reaches the network. */
    var lookup: (String) -> Lookup = { OpenFoodFacts.lookup(it, BuildConfig.VERSION_NAME) }

    /** Looks [barcode] up on a thread of its own, so a slow answer never holds up a meal's save, then hands [done] the result. */
    fun lookupBarcode(barcode: String, done: (Lookup) -> Unit) {
        thread(name = "barcode") {
            val result = runCatching { lookup(barcode) }.getOrDefault(Lookup.Failed)
            main.post { done(result) }
        }
    }

    /**
     * Logs [servings] of [product] as food eaten at [at], confirmed, with its exact calories; a second later while another scan
     * holds that second, removed ones included, so no scan ever replaces another.
     */
    fun addScanned(product: Product, servings: Double, at: OffsetDateTime) {
        val kcal = (product.kcal * servings).roundToInt()
        dispatch { s ->
            var t = at.withNano(0)
            while (FoodLog.scanName(t) in s.foodEstimates) t = t.plusSeconds(1)
            listOf(FoodEstimate(FoodLog.scanName(t), product.name, kcal, kcal, true, product.barcode, product.brand, servings))
        }
    }

    /** Takes a scanned food off its day: the log keeps it unconfirmed, as it keeps a removed photo's estimate. */
    fun removeScanned(est: FoodEstimate) = dispatch { listOf(est.copy(confirmed = false)) }

    /** Logs [est] for [photo] and, once confirmed, teaches [foodMemory] what [photo] looks like. */
    fun confirmFood(photo: File, est: FoodEstimate) {
        dispatch { listOf(est) }
        if (est.confirmed) memoryIo.execute { Classifier.embed(context, photo)?.let { foodMemory.remember(photo.name, est.label, est.kcalLow, est.kcalHigh, it) } }
    }

    private fun forgetFoods(photos: List<File>) = memoryIo.execute { foodMemory.forget(photos.map { it.name }) }

    /** Teaches [foodMemory] the meals confirmed before it existed or since it was cleared, oldest first, once per run. */
    fun backfillFoodMemory() {
        if (backfilled) return
        backfilled = true
        val confirmed = store.state.value.foodEstimates.values.filter { it.confirmed }.associateBy { it.meal }
        val photos = meals.flatMap { it.photos }.filter { it.name in confirmed }
        memoryIo.execute {
            for (photo in photos) {
                if (!photo.exists() || foodMemory.has(photo.name)) continue
                val est = confirmed.getValue(photo.name)
                Classifier.embed(context, photo)?.let { foodMemory.remember(photo.name, est.label, est.kcalLow, est.kcalHigh, it) }
            }
        }
    }

    /** Unconfirms [photos]' estimates, so a later photo saved under the same name starts without one. */
    private fun forgetEstimates(photos: List<File>) =
        dispatch { s -> photos.mapNotNull { s.foodEstimates[it.name]?.takeIf { e -> e.confirmed }?.copy(confirmed = false) } }

    fun startRest(ex: Exercise, setIndex: Int) =
        RestAlarm.start(context, Commands.restSec(ex.tier, ex.scheme.reps, restTargets) ?: ex.tier.defaultRestSec, restLabel(ex, setIndex))
    fun cancelRest() = RestAlarm.cancel(context)
    /** Clearing a set ends the rest it started, and no other. */
    fun cancelRestFor(ex: Exercise, setIndex: Int) = RestAlarm.cancelFor(context, restLabel(ex, setIndex))

    fun rest(nowMillis: Long): RestUi? {
        val end = prefs.restEndMillis
        if (end == 0L) return null
        return RestUi(((end - nowMillis + 999) / 1000).coerceAtLeast(0), prefs.restTotalSec, prefs.restLabel)
    }

    private fun syncUi() = SyncUi(
        folder = prefs.folderUri?.let { mirror.folderName() ?: "Chosen folder" },
        lastSync = prefs.lastSyncMillis.takeIf { it > 0 }?.let {
            val t = Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).toOffsetDateTime()
            "${Fmt.date(t)}, ${Fmt.time(t)}"
        },
        error = prefs.lastSyncError,
    )

    companion object {
        @Volatile private var instance: AppModel? = null
        fun get(context: Context): AppModel = instance ?: synchronized(this) {
            instance ?: AppModel(context.applicationContext).also { instance = it }
        }

        /**
         * Drops the model, so the next [get] builds a fresh one: for tests that share one process. Its threads finish what they hold
         * and stop first, so nothing a test started runs on into the next one.
         */
        internal fun reset() {
            val dropped = synchronized(this) { instance.also { instance = null } } ?: return
            dropped.account.close()
            for (e in listOf(dropped.io, dropped.memoryIo)) {
                e.shutdown()
                check(e.awaitTermination(10, TimeUnit.SECONDS)) { "The model's work was still running 10 s after it was dropped" }
            }
        }
    }
}
