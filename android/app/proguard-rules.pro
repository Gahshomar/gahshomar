# Rules for JNA and the UniFFI bindings come from :core (consumer-rules.pro).

# Garmin Connect IQ Mobile SDK: talks to Garmin Connect over AIDL and reflection.
-keep class com.garmin.android.connectiq.** { *; }
-keep class com.garmin.android.apps.connectmobile.connectiq.** { *; }
-dontwarn com.garmin.**
