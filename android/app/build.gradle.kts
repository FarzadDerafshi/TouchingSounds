import java.util.Properties

// TouchingSounds for Android: a Trusted Web Activity, i.e. a thin app that opens the
// web app full screen in Chrome's engine. It has no code of its own. See ../README.md.

plugins {
    id("com.android.application")
}

fun properties(f: File) = Properties().apply { if (f.exists()) f.inputStream().use { load(it) } }

// The app carries the product version (app/version.py).
val appVersion = Regex("""VERSION = "(\d+\.\d+\.\d+)"""").find(file("../../app/version.py").readText())!!.groupValues[1]
val (major, minor, patch) = appVersion.split(".").map { it.toInt() }

// The server's address and the app ID aren't in git: this is a public repository, and
// an app ID is usually the address backwards.
val own = properties(file("../twa.properties"))
fun own(name: String): String = own.getProperty(name)?.trim()
    ?: throw GradleException("Copy android/twa.properties.example to twa.properties and fill in '$name'.")
val liveHost = own("host")

// Signing key, kept outside git: -PtouchingsoundsKeyProperties=<path>, or the default below.
// Without it the release APK is left unsigned, never signed with a debug key.
val key = properties(
    file(
        providers.gradleProperty("touchingsoundsKeyProperties").orNull
            ?: "${System.getProperty("user.home")}/.android-keys/touchingsounds-key.properties",
    ),
)

fun com.android.build.api.dsl.VariantDimension.opens(scheme: String, host: String, origin: String) {
    manifestPlaceholders["scheme"] = scheme
    manifestPlaceholders["host"] = host
    resValue("string", "launch_url", "$origin/")
    resValue(
        "string", "asset_statements",
        """[{\"relation\": [\"delegate_permission/common.handle_all_urls\"], \"target\": {\"namespace\": \"web\", \"site\": \"$origin\"}}]""",
    )
}

android {
    namespace = "app.touchingsounds"
    compileSdk = 36

    buildFeatures { resValues = true }

    defaultConfig {
        applicationId = own("appId")
        minSdk = 26
        targetSdk = 36
        versionCode = major * 1_000_000 + minor * 100 + patch
        versionName = appVersion
    }

    signingConfigs {
        if (key.containsKey("storeFile")) {
            create("release") {
                storeFile = file(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        // For the emulator only: opens the dev copy with its fake speakers
        // (adb reverse tcp:18000 tcp:18000). Installs next to the real app.
        debug {
            applicationIdSuffix = ".dev"
            opens("http", "localhost", "http://localhost:18000")
        }
        release {
            opens("https", liveHost, "https://$liveHost")
            // Not worth the risk: shrinking saves a few MB and can only be tested on a device.
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

dependencies {
    implementation("com.google.androidbrowserhelper:androidbrowserhelper:2.8.0")
}
