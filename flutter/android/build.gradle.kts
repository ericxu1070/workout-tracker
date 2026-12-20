allprojects {
    repositories {
        google { content { excludeGroup("io.flutter") } }
        /** Google's mirror of Maven Central, before Central: on CI, Central answered Robolectric's large jars with HTTP 429 (#187). */
        maven("https://maven-central.storage-download.googleapis.com/maven2/") { content { excludeGroup("io.flutter") } }
        mavenCentral { content { excludeGroup("io.flutter") } }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
