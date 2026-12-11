import com.vanniktech.maven.publish.JavadocJar
import com.vanniktech.maven.publish.KotlinMultiplatform
import com.vanniktech.maven.publish.MavenPublishBaseExtension
import com.vanniktech.maven.publish.SourcesJar

plugins {
    kotlin("multiplatform") version "2.5.0" apply false
    // Publishing to Maven Central (Central Portal): POM, sources and javadoc jars, signing.
    id("com.vanniktech.maven.publish") version "0.37.0" apply false
}

allprojects {
    group = "org.earthmetrictime"
    version = "0.1.0"
}

// Shared Maven Central metadata for every published module (emt, emt-kotlinx-datetime).
//
// Credentials and the signing key are never stored here. The release job provides them as
// environment variables, which Gradle reads as project properties:
//   ORG_GRADLE_PROJECT_mavenCentralUsername      Central Portal user token name      TODO(owner)
//   ORG_GRADLE_PROJECT_mavenCentralPassword      Central Portal user token password  TODO(owner)
//   ORG_GRADLE_PROJECT_signingInMemoryKey        ASCII-armoured PGP private key      TODO(owner)
//   ORG_GRADLE_PROJECT_signingInMemoryKeyId      last 8 hex digits of the key id (optional)
//   ORG_GRADLE_PROJECT_signingInMemoryKeyPassword  passphrase of that key            TODO(owner)
// Release: ./gradlew publishToMavenCentral   (uploads a deployment; release it in the Portal)
// Check locally without any key: ./gradlew publishToMavenLocal
subprojects {
    // The licence texts ship inside every published jar (main, sources, javadoc).
    tasks.withType<Jar>().configureEach {
        from(rootProject.files("LICENSE-MIT", "LICENSE-APACHE")) { into("META-INF") }
    }
    plugins.withId("com.vanniktech.maven.publish") {
        extensions.configure<MavenPublishBaseExtension> {
            publishToMavenCentral()
            // Sign only when a key is provided, so that publishToMavenLocal works on any machine.
            // Central rejects unsigned uploads, so a release without the key fails at the Portal.
            if (providers.gradleProperty("signingInMemoryKey").isPresent) signAllPublications()
            configure(KotlinMultiplatform(javadocJar = JavadocJar.Empty(), sourcesJar = SourcesJar.Sources()))
            pom {
                url.set("https://earthmetrictime.org")
                inceptionYear.set("2026")
                licenses {
                    license {
                        name.set("MIT")
                        url.set("https://opensource.org/licenses/MIT")
                        distribution.set("repo")
                    }
                    license {
                        name.set("Apache-2.0")
                        url.set("https://www.apache.org/licenses/LICENSE-2.0")
                        distribution.set("repo")
                    }
                }
                developers {
                    developer {
                        // TODO(owner): Central requires at least one developer; replace or extend
                        // with a real maintainer name and e-mail before the first release.
                        id.set("earthmetrictime")
                        name.set("Earth Metric Time contributors")
                        url.set("https://earthmetrictime.org")
                    }
                }
                scm {
                    url.set("https://github.com/wrodenbusch/metric-time")
                    connection.set("scm:git:https://github.com/wrodenbusch/metric-time.git")
                    developerConnection.set("scm:git:ssh://git@github.com/wrodenbusch/metric-time.git")
                }
                issueManagement {
                    system.set("GitHub")
                    url.set("https://github.com/wrodenbusch/metric-time/issues")
                }
            }
        }
    }
}
