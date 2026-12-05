import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val metaProperties = Properties()
providers.fileContents(rootProject.layout.projectDirectory.file("meta.local.properties")).asText.orNull
    ?.reader()?.use { metaProperties.load(it) }

val metaAppId = providers.environmentVariable("META_APP_ID")
    .orElse(providers.gradleProperty("META_APP_ID"))
    .orElse(metaProperties.getProperty("META_APP_ID", "")).get().trim()
val metaClientToken = providers.environmentVariable("META_CLIENT_TOKEN")
    .orElse(providers.gradleProperty("META_CLIENT_TOKEN"))
    .orElse(metaProperties.getProperty("META_CLIENT_TOKEN", "")).get().trim()
val metaEventsEnabled = metaAppId.isNotEmpty() || metaClientToken.isNotEmpty()
require(!metaEventsEnabled || (metaAppId.matches(Regex("[0-9]+")) &&
    metaClientToken.matches(Regex("[A-Za-z0-9]+")))) {
    "Configure both META_APP_ID and META_CLIENT_TOKEN for Meta App Events."
}

android {
    namespace = "com.belucar.beluga"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.belucar.beluga"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "meta_app_id", metaAppId)
        resValue("string", "meta_client_token", metaClientToken)
        manifestPlaceholders["metaEventsEnabled"] = metaEventsEnabled.toString()
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now,
            // so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

dependencies {
    implementation("com.facebook.android:facebook-core:19.0.1")
    // 🔥 Bổ sung dòng này
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
flutter {
    source = "../.."
}
