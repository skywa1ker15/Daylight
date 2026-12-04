# flutter_local_notifications uses Gson with generic type tokens.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
# Google Play Billing
-keep class com.android.vending.billing.** { *; }
# Credential Manager (Google sign-in via google_sign_in 7.x) loads the Play
# Services provider reflectively.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
# Flutter embedding references Play Core (deferred components) optionally.
-dontwarn com.google.android.play.core.**
