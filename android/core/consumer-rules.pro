# JNA and the UniFFI bindings are reached by reflection from native code.
-keep class com.sun.jna.** { *; }
-keepclassmembers class * extends com.sun.jna.** { public *; }
-keep class org.gahshomar.core.** { *; }
-dontwarn java.awt.**
# Room (used by WorkManager, which Glance uses) creates each database's generated _Impl class by
# reflection; R8 removed its constructor and the minified app crashed at start.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
