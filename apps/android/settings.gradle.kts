pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "earth-metric-time-android"

// The Kotlin library is used from source, as an included build: there is one implementation of the
// calendar and the written forms, and the apps cannot drift from it.
includeBuild("../../libs/kotlin") {
    dependencySubstitution {
        substitute(module("org.earthmetrictime:emt")).using(project(":emt"))
    }
}

include(":face", ":app", ":wear", ":watchface")

// Test fixture only, never shipped: a bare watch face whose three complication slots default to this
// project's own data source, so the complication can be seen on an emulator.
include(":complicationProbe")
project(":complicationProbe").projectDir = file("tools/emulator/complication-probe")
