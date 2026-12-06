import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Where the project's own signing key is, on a machine that has it. The
// workflows write this file from the repository's secrets, see
// tool/android_signing.sh.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

// An APK signed without the project's key cannot update the published app.
// Such builds install beside it as a separate app, "SiberiaGB Preview", so a
// test build can be tried without removing the real one.
val preview = !keystorePropertiesFile.exists()

android {
    namespace = "app.syberia.client"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        multiDexEnabled = true
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.syberia.client"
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
        if (preview) {
            applicationIdSuffix = ".preview"
        }
        manifestPlaceholders["appLabel"] = if (preview) "SiberiaGB Preview" else "SiberiaGB"
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeType = "pkcs12"
            }
        }
    }

    // Native libraries are stored compressed. A downloaded APK is about half
    // the size; Android unpacks the libraries once, when it installs the app.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Android installs an update over an app only when both carry the
            // same signature, so every published APK is signed with the
            // project's key. Without the key the debug keys sign, so that
            // `flutter run --release` works anywhere.
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // Keeps what scheduled notifications store (see the file).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // FileProvider, for the downloaded update. The plugins already bring
    // this version; it is named here because the app's own code uses it.
    implementation("androidx.core:core:1.17.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
