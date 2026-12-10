import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("multiplatform")
    id("com.vanniktech.maven.publish")
}

mavenPublishing {
    coordinates("com.earthmetrictime", "emt", version.toString())
    pom {
        name.set("Earth Metric Time")
        description.set("One decimal clock and calendar for the whole Earth (2026@346.534): exact conversion, strict parsing and formatting, dates in words. Kotlin Multiplatform (JVM, JS).")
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
    // Two targets are built and tested: the JVM and JavaScript (run on Node.js). Everything under
    // commonMain uses the common standard library only, and the conformance suite in commonTest
    // runs on both, so the non-JVM code path is exercised against the same vectors.
    jvm {
        compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
    }
    js {
        nodejs()
    }
    sourceSets {
        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
        }
    }
}

tasks.withType<JavaCompile>().configureEach {
    sourceCompatibility = "17"
    targetCompatibility = "17"
}

tasks.withType<org.jetbrains.kotlin.gradle.targets.js.testing.KotlinJsTest>().configureEach {
    environment("EMT_VECTORS", rootProject.file("../../vectors/vectors.json").absolutePath)
}

tasks.withType<Test>().configureEach {
    // The shared conformance suite lives at the repository root; tests read the file itself.
    systemProperty("emt.vectors", rootProject.file("../../vectors/vectors.json").absolutePath)
    testLogging {
        events("failed")
        showStandardStreams = true
    }
}

// Fail `check` (and so `build`) when the public API changes without an updated api/ dump.
tasks.named("check") { dependsOn("checkKotlinAbi") }
