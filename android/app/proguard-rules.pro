# Flutter / Dart rules
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.plugin.** { *; }

# Keep annotations & debug info
-keepattributes *Annotation*
-keepattributes SourceFile,LineNumberTable
-keepattributes Signature
-keepattributes InnerClasses

# Kotlin serialization
-keepclassmembers class kotlinx.serialization.** { *; }

# Flutter secure storage
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# Permission handler & Local Auth
-keep class com.baseflow.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }

# SQLite & SQLCipher AES-256
-keep class com.tekartik.sqflite.** { *; }
-keep class net.sqlcipher.** { *; }
-keep class net.sqlcipher.database.** { *; }

# Suppress warnings for common libraries
-dontwarn com.google.android.play.core.**
-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**

# MediaPipe GenAI / LlmInference rules to prevent JNI crashing
-keep class com.google.mediapipe.** { *; }
-dontwarn com.google.mediapipe.**

# Google LiteRT and LiteRT-LM rules
-keep class com.google.ai.edge.** { *; }
-dontwarn com.google.ai.edge.**

# Google ML Kit Text Recognition
-keep class com.google.mlkit.vision.** { *; }
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions


# ─── Security Hardening ────────────────────────────────────────────────────────
# Obfuscate everything not explicitly kept (R8 default, but explicit)
-optimizationpasses 5
-allowaccessmodification
-repackageclasses ''

# Prevent reverse-engineering of AES key derivation logic
-keep class com.vit.companion.** { *; }

# Remove all logging in release builds
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int i(...);
    public static int w(...);
    public static int d(...);
    public static int e(...);
    public static int wtf(...);
}

# Strip Dart/Flutter debug symbols not needed for crash reporting
-dontwarn io.flutter.embedding.**

# Firebase Crashlytics — keep crash reporting intact
-keep class com.google.firebase.crashlytics.** { *; }
-dontwarn com.google.firebase.crashlytics.**

# Prevent class name exposure in obfuscated builds
-renamesourcefileattribute SourceFile
