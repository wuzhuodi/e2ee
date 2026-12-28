# Flutter & App entrypoints
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.github.wuzhuodi.e2ee.** { *; }

# libsignal / flutter_rust_bridge JNI
-keep class com.sun.jna.** { *; }
-keepclassmembers class * extends com.sun.jna.** { *; }
-dontwarn com.sun.jna.**

# SQLCipher & sqflite_sqlcipher
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }
-keep class com.davidmartos96.sqflite_sqlcipher.** { *; }
-dontwarn net.sqlcipher.**

# BiometricPrompt & AndroidX Security
-keep class androidx.biometric.** { *; }

# flutter_local_notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# video_player / Media3 / ExoPlayer
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**

# Flutter optional Play Store deferred components
-dontwarn com.google.android.play.core.**

# Keep native JNI methods
-keepclasseswithmembernames class * {
    native <methods>;
}
