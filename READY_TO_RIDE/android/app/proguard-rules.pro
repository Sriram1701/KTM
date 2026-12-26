# Flutter & App native channels / BLE / TFT keep rules
-keep class com.readytonavigate.app.** { *; }

# Google Play Billing AIDL/client callbacks
-keep class com.android.billingclient.api.** { *; }
-dontwarn com.android.billingclient.api.**

# Keep reflection/generic signatures & source info for Crashlytics stack traces
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,SourceFile,LineNumberTable
-dontwarn javax.annotation.**
