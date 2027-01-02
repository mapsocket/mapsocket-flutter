group = "com.mapsocket.flutter"
version = "0.3.0"

buildscript {
    val kotlinVersion = "2.4.0"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.1.0")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

// Where the MapSocket Android SDK comes from.
//
// Default: JitPack (the SDK isn't on Maven Central yet). The app resolves this plugin's dependencies with its own
// repositories, so JitPack is added to every project here; apps that set repositories in settings.gradle(.kts)
// (dependencyResolutionManagement) must add `maven { url = uri("https://jitpack.io") }` there themselves.
//
// Local development: publish the SDK to a folder (`./gradlew :mapsocket:publishToMavenLocal
// -Dmaven.repo.local=/some/dir` in mapsocket-android) and set MAPSOCKET_ANDROID_MAVEN_REPO=/some/dir (or the Gradle
// property mapsocket.androidMavenRepo). The plugin then uses com.mapsocket:mapsocket-android:0.3.0 from that folder.
//
// Newer SDK: set the Gradle property mapsocket.androidSdkVersion (e.g. in the app's android/gradle.properties) to use
// a newer MapSocket Android SDK release than the default below, without waiting for a plugin release.
val mapsocketAndroidVersion: String =
    (findProperty("mapsocket.androidSdkVersion") as String?)?.trim()?.removePrefix("v")?.takeIf { it.isNotEmpty() }
        ?: "0.3.0"

val localSdkRepo: String? =
    (findProperty("mapsocket.androidMavenRepo") as String?) ?: System.getenv("MAPSOCKET_ANDROID_MAVEN_REPO")

// An older pin (the 0.2.0 README suggested `mapsocket.androidSdkVersion=0.2.0`) can't compile this plugin: say so plainly
// rather than fail later in compileKotlin on the attestation names. Not for a local SDK folder: an unreleased checkout
// can still carry the previous version number.
if (localSdkRepo == null) {
    val parts = mapsocketAndroidVersion.substringBefore('-').split('.').map { it.toIntOrNull() ?: 0 }
    val (major, minor) = parts.getOrElse(0) { 0 } to parts.getOrElse(1) { 0 }
    if (major == 0 && minor < 3) {
        throw GradleException(
            "mapsocket.androidSdkVersion is $mapsocketAndroidVersion; this mapsocket_flutter version needs the MapSocket " +
                "Android SDK 0.3.0 or later. Raise it or remove the property to use the default.",
        )
    }
}

rootProject.allprojects {
    repositories {
        google()
        mavenCentral()
        if (localSdkRepo != null) {
            maven { url = uri(localSdkRepo) }
        } else {
            maven { url = uri("https://jitpack.io") }
        }
    }
}

plugins {
    id("com.android.library")
}

android {
    namespace = "com.mapsocket.flutter"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    if (localSdkRepo != null) {
        implementation("com.mapsocket:mapsocket-android:$mapsocketAndroidVersion")
    } else {
        implementation("com.github.mapsocket:mapsocket-android:v$mapsocketAndroidVersion")
    }
}
