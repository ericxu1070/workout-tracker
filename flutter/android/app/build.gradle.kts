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
    androidResources { noCompress += "tflite" }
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
    implementation("com.google.mlkit:face-detection:16.1.7")
    implementation("com.google.mlkit:pose-detection:18.0.0-beta5")
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
}
