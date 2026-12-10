import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("multiplatform")
}

kotlin {
    explicitApi()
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
