pluginManagement {
    repositories {
        google()
        /** Google's mirror of Maven Central, before Central: on CI, Central answered Robolectric's large jars with HTTP 429 (#187). */
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        /** The same mirror. It answers 404 for what it lacks, so Gradle then falls through to Central. */
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
    }
}
rootProject.name = "GZCLP"
include(":app")
