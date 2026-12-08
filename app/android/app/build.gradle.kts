import com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // F2: Crashlytics build id. Mapping upload is off (see release below).
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from app/android/key.properties (gitignored, made by
// Joshua; see README "Release build"). No paths or passwords live in this file.
// - missing file → release is debug-signed (CI and local test builds)
// - file with an empty or missing key → build error naming that key only
val keystorePropertiesFile: File = rootProject.file("key.properties")
val hasReleaseKey: Boolean = keystorePropertiesFile.exists()
val keystoreProperties = Properties().apply {
    if (hasReleaseKey) keystorePropertiesFile.inputStream().use { load(it) }
}

fun releaseKey(name: String): String =
    keystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException("key.properties has no value for \"$name\". See README \"Release build\".")

android {
    namespace = "com.joshuamalicse.furkeeper"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications (M5) needs desugaring for scheduled reminders.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.joshuamalicse.furkeeper"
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

    buildFeatures {
        resValues = true
    }

    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            // B3 (Dec 8): the short name under the icon. The ".dev" app ID still
            // keeps it apart from a future prod install.
            resValue("string", "app_name", "FurKeeper")
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                val store = file(releaseKey("storeFile"))
                if (!store.isFile) {
                    throw GradleException("key.properties \"storeFile\" points to a file that does not exist.")
                }
                storeFile = store
                storePassword = releaseKey("storePassword")
                keyAlias = releaseKey("keyAlias")
                keyPassword = releaseKey("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("FurKeeper: no android/key.properties, so release builds are debug-signed (test only).")
                signingConfigs.getByName("debug")
            }
            // F2: no R8 mapping upload from builds (CI has no business
            // talking to Crashlytics). Dart symbols are uploaded by hand,
            // see README "Release build".
            configure<CrashlyticsExtension> {
                mappingFileUploadEnabled = false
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
