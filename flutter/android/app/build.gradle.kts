import com.android.build.api.variant.ResValue

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.gzclp.tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.gzclp.tracker"

        minSdk = 31
        targetSdk = flutter.targetSdkVersion

        versionCode = 100_000 + (System.getenv("VERSION_CODE")?.toInt() ?: 2)
        versionName = System.getenv("VERSION_NAME") ?: flutter.versionName
        manifestPlaceholders["appLabel"] = "Repsilon"
        // Flutter's plugin has already added its three processor types.
        ndk {
            abiFilters.clear()
            abiFilters += "arm64-v8a"
        }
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
    buildFeatures { resValues = true }
    androidResources { noCompress += "tflite" }
    testOptions { unitTests.isIncludeAndroidResources = true }
    val playtest = project.hasProperty("gzclpPlaytest")
    buildTypes.getByName("debug") {
        applicationIdSuffix = if (playtest) ".playtest" else ".debug"
        manifestPlaceholders["appLabel"] = if (playtest) "Repsilon Playtest" else "Repsilon test"
    }
    if (playtest) {
        for (type in listOf(buildTypes.maybeCreate("profile"), buildTypes.getByName("release"))) type.apply {
            applicationIdSuffix = ".playtest"
            manifestPlaceholders["appLabel"] = "Repsilon Playtest"
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// For res/xml/shortcuts.xml, which has to name the package and cannot use a manifest placeholder.
androidComponents.onVariants { variant ->
    variant.resValues.put(variant.makeResValueKey("string", "application_id"), variant.applicationId.map { ResValue(it) })
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
}

val robolectricJars: Configuration by configurations.creating { isTransitive = false }
dependencies { robolectricJars("org.robolectric:android-all-instrumented:15-robolectric-13954326-i7") }
val syncRobolectricJars by tasks.registering(Sync::class) {
    from(robolectricJars)
    into(layout.buildDirectory.dir("robolectric-jars"))
}

tasks.withType<Test>().configureEach {
    dependsOn(syncRobolectricJars)
    systemProperty("robolectric.offline", "true")
    systemProperty("robolectric.dependency.dir", layout.buildDirectory.dir("robolectric-jars").get().asFile.path)
}
