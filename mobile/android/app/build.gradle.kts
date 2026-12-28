import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun properties(f: File) = Properties().apply { if (f.exists()) f.inputStream().use { load(it) } }

// The server's address and the app's ID stay out of git: see app.properties.example.
val own = properties(rootProject.file("../app.properties"))

// The signing key is kept outside the repo.
val keys = properties(file(System.getProperty("user.home") + "/.android-keys/touchingsounds-key.properties"))

android {
    namespace = "app.touchingsounds"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = own.getProperty("appId", "com.example.touchingsounds")
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "TouchingSounds"
    }

    signingConfigs {
        if (keys.containsKey("storeFile")) {
            create("release") {
                storeFile = file(keys.getProperty("storeFile"))
                storePassword = keys.getProperty("storePassword")
                keyAlias = keys.getProperty("keyAlias")
                keyPassword = keys.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // Installs next to the real app and talks to the dev copy.
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "TS dev"
        }
        release {
            // Without the real key the APK stays unsigned: one signed with the debug key
            // could never update an installed app.
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Only ARM is built for release. A stray x86 library from a plugin would make an x86
// device install the app and then crash at start.
androidComponents {
    onVariants(selector().withBuildType("release")) {
        it.packaging.jniLibs.excludes.addAll(listOf("lib/x86_64/**", "lib/x86/**"))
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
