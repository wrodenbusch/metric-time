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
        substitute(module("com.earthmetrictime:emt")).using(project(":emt"))
    }
}

include(":face", ":app", ":wear", ":watchface")
