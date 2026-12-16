# The Flutter plugin names the Chinese, Japanese and Korean recognisers in code Rasid never
# runs; Rasid bundles only Latin and Devanagari, so R8 must not fail on the absent classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit finds its components through reflection on names listed in the manifest; renamed or
# removed classes make the recogniser fail at runtime (NullPointerException on first use).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_latin.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_devanagari.** { *; }
-keep class com.google.android.odml.** { *; }
