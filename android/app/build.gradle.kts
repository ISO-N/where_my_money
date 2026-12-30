import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.isFile) {
        propertiesFile.reader(Charsets.UTF_8).use { load(it) }
    }
}

fun releaseSigningProperty(property: String, environmentVariable: String): String? =
    providers.environmentVariable(environmentVariable).orNull?.takeIf { it.isNotBlank() }
        ?: releaseSigningProperties.getProperty(property)?.takeIf { it.isNotBlank() }

val releaseSigningValues = mapOf(
    "storeFile" to releaseSigningProperty("storeFile", "ANDROID_KEYSTORE_PATH"),
    "storePassword" to releaseSigningProperty("storePassword", "ANDROID_KEYSTORE_PASSWORD"),
    "keyAlias" to releaseSigningProperty("keyAlias", "ANDROID_KEY_ALIAS"),
    "keyPassword" to releaseSigningProperty("keyPassword", "ANDROID_KEY_PASSWORD"),
)
val releaseKeystoreFile = releaseSigningValues["storeFile"]?.let { rootProject.file(it) }

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    group = "verification"
    description = "Checks that a dedicated release signing key is configured."
    doLast {
        val missing = releaseSigningValues.filterValues { it.isNullOrBlank() }.keys
        if (missing.isNotEmpty()) {
            throw GradleException(
                "Release signing is incomplete (missing: ${missing.joinToString()}). " +
                    "Configure android/key.properties or the ANDROID_KEYSTORE_PATH, " +
                    "ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD " +
                    "environment variables. See docs/android-release-signing.md.",
            )
        }
        if (releaseKeystoreFile?.isFile != true) {
            throw GradleException(
                "Release keystore does not exist. Check storeFile in android/key.properties " +
                    "or ANDROID_KEYSTORE_PATH.",
            )
        }
    }
}

android {
    namespace = "wmm.kariscode.top"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "wmm.kariscode.top"
        manifestPlaceholders["appLabel"] = "Where My Money"
        manifestPlaceholders["updateVersion"] = flutter.versionName
        manifestPlaceholders["updateBuild"] = flutter.versionCode.toString()
        manifestPlaceholders["updateInstallEnabled"] = "false"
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

    signingConfigs {
        create("release") {
            storeFile = releaseKeystoreFile
            storePassword = releaseSigningValues["storePassword"]
            keyAlias = releaseSigningValues["keyAlias"]
            keyPassword = releaseSigningValues["keyPassword"]
        }
    }

    buildTypes {
        debug {
            // Flutter drive passes the test file. Flutter test generates a listener entrypoint.
            val target = providers.gradleProperty("target").orNull.orEmpty().replace('\\', '/')
            val integrationTest = target.contains("integration_test/") ||
                target.contains("test/listener_") || target.contains("flutter_test_listener.")
            applicationIdSuffix = if (integrationTest) ".integration" else ".debug"
            versionNameSuffix = "-debug"
            manifestPlaceholders["appLabel"] = if (integrationTest) "WMM Test" else "WMM Debug"
        }
        release {
            signingConfig = signingConfigs.getByName("release")
            manifestPlaceholders["updateInstallEnabled"] = "true"
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core:1.18.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}
