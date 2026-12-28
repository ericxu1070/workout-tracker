import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val appProperties = Properties().apply { rootProject.file("../app.properties").inputStream().use(::load) }
val appName: String = appProperties.getProperty("APP_NAME")

android {
    namespace = "dev.gzclp.tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = appProperties.getProperty("APP_ID")

        minSdk = 31
        targetSdk = flutter.targetSdkVersion

        versionCode = 100_000 + (System.getenv("VERSION_CODE")?.toInt() ?: 2)
        versionName = System.getenv("VERSION_NAME") ?: flutter.versionName
        manifestPlaceholders["appLabel"] = appName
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
    androidResources { noCompress += "tflite" }
    testOptions { unitTests.isIncludeAndroidResources = true }
    val playtest = project.hasProperty("gzclpPlaytest")
    buildTypes.getByName("debug") {
        applicationIdSuffix = if (playtest) ".playtest" else ".debug"
        manifestPlaceholders["appLabel"] = if (playtest) "$appName Playtest" else "$appName test"
    }
    if (playtest) {
        for (type in listOf(buildTypes.maybeCreate("profile"), buildTypes.getByName("release"))) type.apply {
            applicationIdSuffix = ".playtest"
            manifestPlaceholders["appLabel"] = "$appName Playtest"
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

/** The icon's menu as `res/xml/shortcuts.xml`: Android reads the package in it as written, and debug builds have another one. */
abstract class IconMenu : DefaultTask() {
    @get:InputFile @get:PathSensitive(PathSensitivity.NONE) abstract val menu: RegularFileProperty
    @get:Input abstract val app: Property<String>
    @get:OutputDirectory abstract val res: DirectoryProperty

    @TaskAction
    fun write() = res.file("xml/shortcuts.xml").get().asFile.run {
        parentFile.mkdirs()
        writeText(menu.get().asFile.readText().replace("\${applicationId}", app.get()))
    }
}

androidComponents.onVariants { variant ->
    val menu = tasks.register<IconMenu>("${variant.name}IconMenu") {
        menu = file("src/main/menu/shortcuts.xml")
        app = variant.applicationId
    }
    variant.sources.res!!.addGeneratedSourceDirectory(menu, IconMenu::res)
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
