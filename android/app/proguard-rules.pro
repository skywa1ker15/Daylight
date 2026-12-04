# flutter_local_notifications uses Gson with generic type tokens.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
# Google Play Billing
-keep class com.android.vending.billing.** { *; }
