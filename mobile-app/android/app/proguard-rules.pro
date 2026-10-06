# Flutter ProGuard Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }
-dontwarn io.flutter.embedding.**

# Play Store deferred components (not used)
-dontwarn com.google.android.play.core.**

# Google ML Kit Barcode Scanning & Vision (Prevent R8 stripping & NPE on Chinese/Vivo ROMs)
-keep class com.google.mlkit.** { *; }
-keep interface com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class com.google.android.libraries.barhopper.** { *; }
-dontwarn com.google.android.gms.**
-dontwarn com.google.android.libraries.barhopper.**

# Firebase ComponentRegistrar (Discovered via AndroidManifest metadata & loaded via reflection)
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
    public java.util.List getComponents();
}
-keep class com.google.firebase.components.** { *; }
-dontwarn com.google.firebase.components.**

# CameraX & Mobile Scanner
-keep class androidx.camera.** { *; }
-keep class dev.steenbakker.mobile_scanner.** { *; }
-dontwarn androidx.camera.**
-dontwarn dev.steenbakker.mobile_scanner.**
