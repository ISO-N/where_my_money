plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "top.kariscode.wmm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The production identity: the ledger lives under /data/data/<id>/no_backup/,
        // so changing it moves every existing install to its own private directory.
        // (https://developer.android.com/studio/build/application-id.html)
        applicationId = "top.kariscode.wmm"
        // Launcher label. Debug and profile builds override it so both installs are
        // distinguishable on the device.
        manifestPlaceholders["appName"] = "Where My Money"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        // Debug and profile installs get their own application id, so their ledger,
        // media copies and drafts live in a private directory next to the release
        // install instead of overwriting it. Profile reuses the debug identity: it
        // runs the same sources and must never touch the production ledger.
        getByName("debug") {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appName"] = "WMM Debug"
        }
        // The Flutter Gradle plugin creates the profile build type while applying
        // itself, so it is only configured here.
        getByName("profile") {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appName"] = "WMM Debug"
        }
        getByName("release") {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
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
