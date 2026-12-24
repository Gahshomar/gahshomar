// A Home Screen for tests: it holds the app's widgets as a launcher does, so that they can be checked in the
// released, minified APK (scripts/released-widgets.sh). Never shipped.
plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "org.gahshomar.homescreen"
    compileSdk = 37
    compileSdkMinor = 2
    defaultConfig {
        applicationId = "org.gahshomar.homescreen"
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    androidTestImplementation(libs.androidx.test.core)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.uiautomator)
}
