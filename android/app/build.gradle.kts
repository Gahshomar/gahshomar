import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.roborazzi)
    alias(libs.plugins.ksp)
}

val releaseVersion = Properties().apply { rootProject.file("version.properties").inputStream().use { load(it) } }

android {
    namespace = "org.gahshomar.app"
    compileSdk = 37
    compileSdkMinor = 2
    ndkVersion = libs.versions.ndk.get()
    defaultConfig {
        applicationId = "org.gahshomar.gahshomar"
        minSdk = 26
        targetSdk = 36
        // android/version.properties, unless CI passes -PversionCode/-PversionName (test builds).
        versionCode = ((findProperty("versionCode") as String?) ?: releaseVersion.getProperty("versionCode")).toInt()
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
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("test")
        }
        debug { signingConfig = signingConfigs.getByName("test") }
    }
    // play: Google Play and GitHub releases, with watch sync (Wear OS Data Layer).
    // foss: F-Droid, only free software (no watch sync). Same id and key, so either updates the other.
    flavorDimensions += "store"
    productFlavors {
        create("play") { dimension = "store" }
        create("foss") { dimension = "store" }
    }
    // No encrypted dependency report in the APK: F-Droid can't read it, and it is different in
    // every build (the APK would not be reproducible). Play still gets it in the bundle.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = true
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
    packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
}

dependencies {
    implementation(project(":core"))
    implementation(libs.appfunctions)
    ksp(libs.appfunctions.compiler)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.foundation)
    implementation(libs.compose.icons)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.activity.compose)
    implementation(libs.core.ktx)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.window)
    implementation(libs.glance.appwidget)
    implementation(libs.glance.material3)
    "playImplementation"(libs.play.wearable)
    // The Play services library asks for a 2019 version, which Play reports as outdated.
    constraints { "playImplementation"(libs.fragment) }
    debugImplementation(libs.compose.ui.tooling)
    debugImplementation(libs.compose.ui.test.manifest)

    testImplementation(libs.junit)
    testImplementation(libs.jna.jar)
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.androidx.test.core)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.uiautomator)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
}
