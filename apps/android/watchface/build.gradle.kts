plugins {
    alias(libs.plugins.android.application)
}

// A Watch Face Format face is a resource-only APK: one XML document that the watch's own
// renderer draws. There is no code in it at all (android:hasCode="false").
android {
    namespace = "com.earthmetrictime.watchface"
    compileSdk { version = release(37) { minorApiLevel = 2 } }

    defaultConfig {
        applicationId = "com.earthmetrictime.app.watchface"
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
