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
        // The release workflow sets these from the tag and the commit count; local builds keep the defaults.
        versionCode = System.getenv("VERSION_CODE")?.toInt() ?: 2
        versionName = System.getenv("VERSION_NAME") ?: "2.0"
        manifestPlaceholders["appLabel"] = "Repsilon"
        // Accounts: the Supabase project and the Google web client id (Credential Manager's serverClientId). All three are public by design.
        buildConfigField("String", "SUPABASE_URL", "\"https://ievaikqxvgoljfxexldp.supabase.co\"")
        buildConfigField("String", "SUPABASE_KEY", "\"sb_publishable__19yVLRPbffEWPDPF9vXNQ_LkZ0_Yn_\"")
        buildConfigField("String", "GOOGLE_CLIENT_ID", "\"969448638487-dgasus69eh9jll7heddc4uamg95u4aoj.apps.googleusercontent.com\"")
        firebase("", "", "", "")
    }
    // Only when RELEASE_KEYSTORE is set (CI, or a local signed build); otherwise release builds stay unsigned.
    System.getenv("RELEASE_KEYSTORE")?.let { store ->
        signingConfigs.create("release") {
            storeFile = file(store)
            storePassword = System.getenv("RELEASE_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("RELEASE_KEY_ALIAS")
            keyPassword = System.getenv("RELEASE_KEY_PASSWORD")
        }
        buildTypes.getByName("release").signingConfig = signingConfigs.getByName("release")
    }
    // Debug builds install beside the release app (which is signed with another key), with their own data and name.
    buildTypes.getByName("debug") {
        applicationIdSuffix = ".debug"
        manifestPlaceholders["appLabel"] = "Repsilon test"
        // Never the real project: the local stack (`supabase start`) as the emulator reaches the host, with its publishable key.
        buildConfigField("String", "SUPABASE_URL", "\"http://10.0.2.2:54321\"")
        buildConfigField("String", "SUPABASE_KEY", "\"sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH\"")
        firebase("", "", "", "")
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
    implementation("androidx.health.connect:connect-client:1.1.0-beta01")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    // LiteRT, TensorFlow Lite's successor with the same Interpreter API: TFLite 2.14 runs the food model's int8 kernels but returns zeros.
    implementation("com.google.ai.edge.litert:litert:1.4.2")
    // Sign in with Google: Credential Manager and its Google ID token. The newest that build at compileSdk 35.
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    implementation("com.google.firebase:firebase-messaging:26.0.2")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.78.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.78.0")
    testImplementation(platform("androidx.compose:compose-bom:2025.05.01"))
    testImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

/**
 * Push (Firebase Cloud Messaging), from the Firebase console's Android app for this build's application id: project id, mobilesdk_app_id,
 * API key and project number. Public identifiers, like the Supabase publishable key. Any one empty turns push off. See "Turn push on" in
 * supabase/README.md.
 */
fun com.android.build.api.dsl.VariantDimension.firebase(projectId: String, appId: String, apiKey: String, senderId: String) {
    buildConfigField("String", "FIREBASE_PROJECT_ID", "\"$projectId\"")
    buildConfigField("String", "FIREBASE_APP_ID", "\"$appId\"")
    buildConfigField("String", "FIREBASE_API_KEY", "\"$apiKey\"")
    buildConfigField("String", "FIREBASE_SENDER_ID", "\"$senderId\"")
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

tasks.withType<Test>().configureEach {
    dependsOn(syncRobolectricJars)
    maxHeapSize = "2g"
    systemProperty("robolectric.offline", "true")
    systemProperty("robolectric.dependency.dir", layout.buildDirectory.dir("robolectric-jars").get().asFile.path)
    val testTmp = testTmp(name)
    systemProperty("java.io.tmpdir", testTmp.path)
    doFirst {
        testTmp.deleteRecursively()
        testTmp.mkdirs()
        logger.lifecycle("Test temp files in $testTmp")
    }
    addTestListener(object : TestListener {
        override fun beforeSuite(suite: TestDescriptor) {}
        override fun beforeTest(test: TestDescriptor) {}
        override fun afterTest(test: TestDescriptor, result: TestResult) {}
        override fun afterSuite(suite: TestDescriptor, result: TestResult) { if (suite.parent == null) testTmp.deleteRecursively() }
    })
    systemProperty("gzclp.shots", providers.gradleProperty("gzclpShots").getOrElse(layout.buildDirectory.dir("shots").get().asFile.path))
    // -PgzclpFontScale=1.3 renders every screenshot at that system font size, to catch truncation.
    providers.gradleProperty("gzclpFontScale").orNull?.let { systemProperty("gzclp.fontScale", it) }
    // -PgzclpMonkey=2000 lengthens MonkeyTest's run; -PgzclpMonkeyShots=/path saves every 20th screen of it.
    providers.gradleProperty("gzclpMonkey").orNull?.let { systemProperty("gzclp.monkey", it) }
    providers.gradleProperty("gzclpMonkeyShots").orNull?.let { systemProperty("gzclp.monkeyShots", it) }
}
