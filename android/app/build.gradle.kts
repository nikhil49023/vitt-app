import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")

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

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        // Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (providers.environmentVariable("VITT_BENCHMARK_BUILD").orNull == "1")
            "com.vit.companion.benchmark" else "com.vit.companion"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        manifestPlaceholders["vittAppLabel"] = if (providers.environmentVariable("VITT_BENCHMARK_BUILD").orNull == "1") "VITT Test" else "VITT"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Flutter populates DefaultConfig ABI filters; a build-type filter
        // merges with that set. Override DefaultConfig for release tasks too.
        if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }) {
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a")
            }
        }
        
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

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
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
    testImplementation("junit:junit:4.13.2")
    // Direct API for consent-gated initialization; OCR plugin dependencies are runtime-only.
    implementation("com.google.mlkit:common:18.11.0")

    implementation("com.google.ai.edge.litertlm:litertlm-android:0.17.1")
    // Verified arm64 LOAD + RELRO alignment in the actual vendor AARs.
    implementation("net.zetetic:sqlcipher-android:4.19.1@aar")
    implementation("androidx.datastore:datastore:1.2.1")
    implementation("androidx.datastore:datastore-preferences:1.2.1")
    
    // FFI support for Dart
    implementation("androidx.annotation:annotation:1.7.0")
}
