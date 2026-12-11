import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("multiplatform")
    id("com.vanniktech.maven.publish")
}

mavenPublishing {
    coordinates("org.earthmetrictime", "emt-kotlinx-datetime", version.toString())
    pom {
        name.set("Earth Metric Time for kotlinx-datetime")
        description.set("Adapters between Earth Metric Time and kotlinx-datetime (LocalDateTime, LocalDate, TimeZone).")
    }
}

kotlin {
    explicitApi()
    // Consumers need Kotlin 2.4 or later: the published dependency is kotlin-stdlib 2.5.0, whose
    // metadata a compiler reads at most one version ahead, and the library itself is compiled at
    // language and API level 2.4. (Pinning stdlib 2.3 is not possible: Kotlin/JS 2.5 refuses it.)
    // The public API is recorded in api/ and checked by `check`; run updateKotlinAbi to accept a change.
    @OptIn(org.jetbrains.kotlin.gradle.dsl.abi.ExperimentalAbiValidation::class)
    abiValidation()
    compilerOptions {
        apiVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.KOTLIN_2_4)
        languageVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.KOTLIN_2_4)
    }
    jvm {
        compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
    }
    sourceSets {
        commonMain.dependencies {
            api(project(":emt"))
            api("org.jetbrains.kotlinx:kotlinx-datetime:0.8.0")
        }
        jvmTest.dependencies {
            implementation(kotlin("test"))
        }
    }
}

tasks.withType<Test>().configureEach {
    testLogging { events("failed"); showStandardStreams = true }
}

// Fail `check` (and so `build`) when the public API changes without an updated api/ dump.
tasks.named("check") { dependsOn("checkKotlinAbi") }
