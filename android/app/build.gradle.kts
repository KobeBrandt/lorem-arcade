import java.io.FileInputStream
import java.util.Properties

// Release signing: android/key.properties (git-ignored) holds storeFile,
// storePassword, keyAlias and keyPassword. Without it, release builds
// fall back to the debug key so `flutter run --release` still works, and a
// warning is printed because such a build must not be uploaded to Play.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "kbrandt.dev.lorem_arcade"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "kbrandt.dev.lorem_arcade"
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
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
        // With the release key at hand, debug builds use it too, so a debug
        // build installs over a release from GitHub (and back) without
        // wiping progress. Android refuses an update signed by another key.
        debug {
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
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

if (!keystorePropertiesFile.exists()) {
    // Warn only when a release variant is actually built, not on every sync.
    tasks.matching { it.name.startsWith("assemble") || it.name.startsWith("bundle") }
        .matching { it.name.contains("Release") }
        .configureEach {
            doFirst {
                // Flutter runs Gradle in quiet mode, which hides warn-level
                // messages; quiet-level messages always show.
                logger.quiet(
                    "WARNING: key.properties not found: release build is signed with the DEBUG key. " +
                        "Not for Play Store upload.",
                )
            }
        }
}
