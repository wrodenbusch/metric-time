plugins {
    alias(libs.plugins.android.application)
}

// TEST FIXTURE, never shipped. See settings.gradle.kts.
// renderer draws. There is no code in it at all (android:hasCode="false").
android {
    namespace = "org.earthmetrictime.probe"
    compileSdk { version = release(37) { minorApiLevel = 2 } }

    defaultConfig {
        applicationId = "org.earthmetrictime.app.probe"
        // Watch Face Format version 3 (needed for [TIMEZONE_OFFSET_MINUTES_DST]) is Wear OS 5.1, API 35.
        minSdk = 35
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = false
        }
    }
    lint {
        abortOnError = true
    }
}
