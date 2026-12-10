import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("multiplatform")
}

kotlin {
    explicitApi()
    // Only the JVM target is built and tested today. Everything under commonMain uses the common
    // standard library only, so further targets (native, js, wasm) are a matter of declaring them.
    jvm {
        compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
    }
    sourceSets {
        jvmTest.dependencies {
            implementation(kotlin("test"))
            implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
        }
    }
}

tasks.withType<JavaCompile>().configureEach {
    sourceCompatibility = "17"
    targetCompatibility = "17"
}

tasks.withType<Test>().configureEach {
    // The shared conformance suite lives at the repository root; tests read the file itself.
    systemProperty("emt.vectors", rootProject.file("../../vectors/vectors.json").absolutePath)
    testLogging {
        events("failed")
        showStandardStreams = true
    }
}
