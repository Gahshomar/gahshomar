import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.roborazzi)
}

val releaseVersion = Properties().apply { rootProject.file("version.properties").inputStream().use { load(it) } }

android {
    namespace = "org.gahshomar.wear"
    compileSdk = 37
    compileSdkMinor = 2
    ndkVersion = libs.versions.ndk.get()
    defaultConfig {
        // The same id and key as the phone app: the watch then gets the phone's events.
        applicationId = "org.gahshomar.gahshomar"
        // Wear OS 4: the oldest the app is run on (rule wear-os-4-minimum).
        minSdk = 33
        targetSdk = 36
        // android/version.properties, unless CI passes -PversionCode/-PversionName (test builds).
        // The phone's code + 1 for releases; + 100000 for test builds, as before (sideloaded
        // test builds must keep going up).
        versionCode = (findProperty("versionCode") as String?)?.let { it.toInt() + 100_000 }
            ?: (releaseVersion.getProperty("versionCode").toInt() + 1)
        versionName = (findProperty("versionName") as String?) ?: releaseVersion.getProperty("versionName")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    signingConfigs {
        // A test key, committed on purpose so anyone can build an installable APK and the phone
        // and watch apps share one key (the watch only gets the phone's events then).
        create("test") {
            storeFile = rootProject.file("signing/test.keystore")
            storePassword = "android"
            keyAlias = "gahshomar"
            keyPassword = "android"
        }
        // The release key, from CI secrets (android.yml writes the keystore file). Without it,
        // release builds fall back to the test key.
        System.getenv("ANDROID_KEYSTORE")?.takeIf { File(it).isFile }?.let { path ->
            create("release") {
                storeFile = File(path)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            // Function names of the Rust core, in the bundle only: Play shows them in crash reports.
            ndk.debugSymbolLevel = "SYMBOL_TABLE"
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("test")
        }
        debug { signingConfig = signingConfigs.getByName("test") }
    }
    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.all {
            it.systemProperty("jna.library.path", File(rootDir.parentFile, "target/release").path)
            it.systemProperty("robolectric.pixelCopyRenderMode", "hardware")
        }
    }
}

dependencies {
    implementation(project(":core"))
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.wear.compose.material3)
    implementation(libs.wear.compose.foundation)
    implementation(libs.wear.compose.navigation)
    implementation(libs.activity.compose)
    implementation(libs.core.ktx)
    implementation(libs.wear.tiles)
    implementation(libs.wear.protolayout)
    implementation(libs.wear.protolayout.expression)
    implementation(libs.wear.complications)
    implementation(libs.play.wearable)
    // The Play services library asks for a 2019 version, which Play reports as outdated.
    constraints { implementation(libs.fragment) }
    implementation(libs.concurrent.futures)
    debugImplementation(libs.compose.ui.tooling)
    // Draws the tile in the unit tests; debug only because AGP merges no resources from test dependencies.
    debugImplementation(libs.wear.tiles.renderer)

    testImplementation(libs.junit)
    testImplementation(libs.jna.jar)
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.androidx.test.core)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)
    debugImplementation(libs.compose.ui.test.manifest)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
}
