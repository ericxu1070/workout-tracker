import java.lang.management.ManagementFactory

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("io.github.takahirom.roborazzi")
}

android {
    namespace = "dev.gzclp.tracker"
    compileSdk = 35
    buildToolsVersion = "35.0.0"
    defaultConfig {
        applicationId = "dev.gzclp.tracker"
        minSdk = 31
        targetSdk = 35
        versionCode = System.getenv("VERSION_CODE")?.toInt() ?: 2
        versionName = System.getenv("VERSION_NAME") ?: "2.0"
        manifestPlaceholders["appLabel"] = "Repsilon"
        buildConfigField("String", "SUPABASE_URL", "\"https://ievaikqxvgoljfxexldp.supabase.co\"")
        buildConfigField("String", "SUPABASE_KEY", "\"sb_publishable__19yVLRPbffEWPDPF9vXNQ_LkZ0_Yn_\"")
        buildConfigField("String", "GOOGLE_CLIENT_ID", "\"969448638487-dgasus69eh9jll7heddc4uamg95u4aoj.apps.googleusercontent.com\"")
    }
    System.getenv("RELEASE_KEYSTORE")?.let { store ->
        signingConfigs.create("release") {
            storeFile = file(store)
            storePassword = System.getenv("RELEASE_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("RELEASE_KEY_ALIAS")
            keyPassword = System.getenv("RELEASE_KEY_PASSWORD")
        }
        buildTypes.getByName("release").signingConfig = signingConfigs.getByName("release")
    }
    buildTypes.getByName("debug") {
        applicationIdSuffix = ".debug"
        manifestPlaceholders["appLabel"] = "Repsilon test"
        buildConfigField("String", "SUPABASE_URL", "\"http://10.0.2.2:54321\"")
        buildConfigField("String", "SUPABASE_KEY", "\"sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH\"")
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    androidResources { noCompress += "tflite" }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testOptions { unitTests.isIncludeAndroidResources = true }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.05.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.documentfile:documentfile:1.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("com.google.ai.edge.litert:litert:1.4.2")
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.78.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.78.0")
    testImplementation(platform("androidx.compose:compose-bom:2025.05.01"))
    testImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

/**
 * Robolectric's Android jar, one per SDK the tests run on (35, from `@Config(sdk = [35])` and targetSdk). Gradle resolves it into its
 * cache (and CI's), from the mirror set in settings.gradle.kts, and the tests run Robolectric offline: Robolectric's own download from
 * Maven Central got HTTP 429 and failed every test class (#187). The version is Robolectric's for that SDK (`DefaultSdkProvider`), so a
 * Robolectric bump may need a new one here; offline, a wrong version fails at once with "Unable to locate dependency".
 */
val robolectricJars: Configuration by configurations.creating { isTransitive = false }
dependencies { robolectricJars("org.robolectric:android-all-instrumented:15-robolectric-13954326-i7") }
val syncRobolectricJars by tasks.registering(Sync::class) {
    from(robolectricJars)
    into(layout.buildDirectory.dir("robolectric-jars"))
    doLast { logger.lifecycle("Robolectric jars from Gradle: ${destinationDir.list()?.sorted()}") }
}

/**
 * Where the test task [task] keeps its JVM's temp files: emptied before a run and removed after it, passed or failed, since the
 * tests' temp dirs are never deleted on their own. In RAM when /dev/shm has room, one dir per checkout and task, because the
 * app's log syncs to disk on every write: a whole suite took 64 minutes on an encrypted disk and 16 in RAM. Under build/
 * anywhere else.
 */
fun testTmp(task: String): File {
    val shm = File("/dev/shm")
    val inRam = shm.isDirectory && shm.canWrite() && shm.usableSpace > 2L shl 30
    return if (inRam) File(shm, "repsilon-test-${Integer.toHexString(projectDir.path.hashCode())}-$task") else layout.buildDirectory.dir("tmp/test-jvm").get().asFile
}

/**
 * Test JVMs to run at once: one per core, as many as fit in the memory free now (`MemAvailable`, which counts reclaimable cache)
 * after this daemon grows to its full heap. Each takes [testForkHeapGb] of heap plus about a gigabyte of metaspace, Robolectric's
 * Android jar and native graphics.
 */
val testForkHeapGb = 2
val testForks: Int = run {
    val gb = 1L shl 30
    val available = File("/proc/meminfo").takeIf { it.canRead() }?.useLines { lines -> lines.firstOrNull { it.startsWith("MemAvailable:") } }
        ?.split(Regex("\\s+"))?.get(1)?.toLong()?.times(1024)
        ?: (ManagementFactory.getOperatingSystemMXBean() as com.sun.management.OperatingSystemMXBean).freeMemorySize
    val runtime = Runtime.getRuntime()
    val budget = available - (runtime.maxMemory() - runtime.totalMemory())
    (budget / ((testForkHeapGb + 1) * gb)).toInt().coerceIn(1, runtime.availableProcessors())
}

/** Recording keeps one test JVM: `ScreenShots` peaks near its 2 GB heap, and in a fork beside other classes it ran out. */
gradle.taskGraph.whenReady {
    if (allTasks.any { it.name.startsWith("recordRoborazzi") } || providers.gradleProperty("roborazzi.test.record").orNull == "true") {
        tasks.withType<Test>().configureEach { maxParallelForks = 1 }
    }
}

tasks.withType<Test>().configureEach {
    dependsOn(syncRobolectricJars)
    maxHeapSize = "${testForkHeapGb}g"
    maxParallelForks = testForks
    systemProperty("robolectric.offline", "true")
    systemProperty("robolectric.dependency.dir", layout.buildDirectory.dir("robolectric-jars").get().asFile.path)
    val testTmp = testTmp(name)
    systemProperty("java.io.tmpdir", testTmp.path)
    doFirst {
        testTmp.deleteRecursively()
        testTmp.mkdirs()
        logger.lifecycle("Test temp files in $testTmp; up to $maxParallelForks test JVMs")
    }
    addTestListener(object : TestListener {
        override fun beforeSuite(suite: TestDescriptor) {}
        override fun beforeTest(test: TestDescriptor) {}
        override fun afterTest(test: TestDescriptor, result: TestResult) {}
        override fun afterSuite(suite: TestDescriptor, result: TestResult) { if (suite.parent == null) testTmp.deleteRecursively() }
    })
    systemProperty("gzclp.shots", providers.gradleProperty("gzclpShots").getOrElse(layout.buildDirectory.dir("shots").get().asFile.path))
    providers.gradleProperty("gzclpFontScale").orNull?.let { systemProperty("gzclp.fontScale", it) }
    providers.gradleProperty("gzclpUpdateGolden").orNull?.let { systemProperty("gzclp.updateGolden", it) }
    providers.gradleProperty("gzclpOracleCorpus").orNull?.let { systemProperty("gzclp.oracleCorpus", it) }
    providers.gradleProperty("gzclpOracleCount").orNull?.let { systemProperty("gzclp.oracleCount", it) }
    providers.gradleProperty("gzclpOracleSeed").orNull?.let { systemProperty("gzclp.oracleSeed", it) }
    providers.gradleProperty("gzclpOracleIn").orNull?.let { systemProperty("gzclp.oracleIn", it) }
    providers.gradleProperty("gzclpOracleOut").orNull?.let { systemProperty("gzclp.oracleOut", it) }
    providers.gradleProperty("gzclpOracleToday").orNull?.let { systemProperty("gzclp.oracleToday", it) }
    providers.gradleProperty("gzclpOracleScripts").orNull?.let { systemProperty("gzclp.oracleScripts", it) }
    providers.gradleProperty("gzclpMonkey").orNull?.let { systemProperty("gzclp.monkey", it) }
    providers.gradleProperty("gzclpMonkeyShots").orNull?.let { systemProperty("gzclp.monkeyShots", it) }
}
