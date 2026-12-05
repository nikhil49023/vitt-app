import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")

    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

val localProperties = Properties().apply {
    val localPropertiesFile = rootProject.file("local.properties")
    if (localPropertiesFile.exists()) {
        localPropertiesFile.inputStream().use { load(it) }
    }
}

fun loadSecret(propertyName: String): String {
    return (System.getenv(propertyName) ?: localProperties.getProperty(propertyName) ?: "").trim()
}

fun toBuildConfigString(value: String): String {
    val escaped = value.replace("\\", "\\\\").replace("\"", "\\\"")
    return "\"$escaped\""
}

val keyProperties = Properties().apply {
    val keyPropertiesFile = rootProject.file("key.properties")
    if (keyPropertiesFile.exists()) {
        keyPropertiesFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "com.vit.companion"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    signingConfigs {
        create("release") {
            val storeFileProp = keyProperties.getProperty("storeFile")
            if (storeFileProp != null) {
                storeFile = file(storeFileProp)
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        // Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.vit.companion"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("String", "HF_API_TOKEN", toBuildConfigString(loadSecret("HF_API_TOKEN")))
        
        // Native library paths for Rust FFI
        externalNativeBuild {
            cmake {
                cppFlags += ""
                arguments += "-DANDROID_STL=c++_shared"
            }
        }
    }


    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")

            // R8 shrinking — removes unused Java/Kotlin code and obfuscates
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )

            // Only ship arm64 for release (x86_64 is emulator-only)
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a")
                debugSymbolLevel = "SYMBOL_TABLE"
            }
        }
    }
}

flutter {
    source = "../.."
}

// Source sets for native libraries
android {
    sourceSets {
        getByName("main") {
            jniLibs.srcDirs()
            jniLibs.srcDirs("src/main/jniLibs")
        }
    }
}

dependencies {
    // Import the Firebase BoM — manages all Firebase library versions
    implementation(platform("com.google.firebase:firebase-bom:34.14.0"))

    // Firebase Analytics (version managed by BoM)
    implementation("com.google.firebase:firebase-analytics")
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.13.1")
    
    // FFI support for Dart
    implementation("androidx.annotation:annotation:1.7.0")
}
