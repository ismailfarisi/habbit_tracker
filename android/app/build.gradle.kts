import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Local release signing. android/key.properties is ignored by Git and absent in CI,
// where release builds stay unsigned and are signed by a separate job.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.reader(Charsets.UTF_8).use { load(it) }
}

fun keyProperty(name: String): String? = keyProperties.getProperty(name)?.takeIf { it.isNotBlank() }

val hasReleaseKey = keyProperty("storeFile") != null && keyProperty("storePassword") != null
if (rootProject.file("key.properties").exists() && !hasReleaseKey) {
    logger.warn("android/key.properties needs storeFile and storePassword. Release builds will be UNSIGNED.")
}

android {
    namespace = "com.ismailfarisi.habit_tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "29.0.14206865"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.ismailfarisi.habit_tracker"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keyProperty("storeFile")!!)
                storePassword = keyProperty("storePassword")
                keyAlias = keyProperty("keyAlias") ?: "upload"
                keyPassword = keyProperty("keyPassword") ?: keyProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Only CI previews opt in to a disposable debug signature.
            // The CI production signing job runs separately, outside Gradle.
            if (System.getenv("ANDROID_PREVIEW_BUILD") == "true") {
                signingConfig = signingConfigs.getByName("debug")
            } else if (hasReleaseKey) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.12")
}
