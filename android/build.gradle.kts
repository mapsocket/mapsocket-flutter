group = "com.mapsocket.flutter"
version = "0.1.2"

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
// property mapsocket.androidMavenRepo). The plugin then uses com.mapsocket:mapsocket-android:0.2.0 from that folder.
//
// Newer SDK: set the Gradle property mapsocket.androidSdkVersion (e.g. in the app's android/gradle.properties) to use
// a newer MapSocket Android SDK release than the default below, without waiting for a plugin release.
val mapsocketAndroidVersion: String =
    (findProperty("mapsocket.androidSdkVersion") as String?)?.trim()?.removePrefix("v")?.takeIf { it.isNotEmpty() }
        ?: "0.2.0"
val localSdkRepo: String? =
    (findProperty("mapsocket.androidMavenRepo") as String?) ?: System.getenv("MAPSOCKET_ANDROID_MAVEN_REPO")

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
