// The shared Android library: the Rust core (built with cargo-ndk), its UniFFI Kotlin
// bindings (generated from the built library) and the Kotlin both apps share.
import org.gradle.api.tasks.Exec

plugins {
    alias(libs.plugins.android.library)
}

val repo: File = rootDir.parentFile
val cargoTarget = File(repo, "target")
val hostLib = File(cargoTarget, "release/libgahshomar_ffi.so")
val bindingsDir = layout.buildDirectory.dir("generated/uniffi/kotlin")
val jniDir = layout.buildDirectory.dir("rustJniLibs")
// ABIs to build; CI or a quick local build can narrow it: -PrustAbis=x86_64
val ndkVer = libs.versions.ndk.get()
val abis = (findProperty("rustAbis") as String? ?: "arm64-v8a,armeabi-v7a,x86_64").split(",")

// cargo from CARGO_HOME (rustup's place) when there is one: a build started without rustup's
// PATH (F-Droid's build server) still finds it.
val cargoHome = System.getenv("CARGO_HOME") ?: "${System.getProperty("user.home")}/.cargo"
val cargo = File(cargoHome, "bin/cargo").takeIf { it.canExecute() }?.path ?: "cargo"

val cargoHost = tasks.register<Exec>("cargoHost") {
    description = "Builds the core for this machine: for the Kotlin bindings and the JVM unit tests."
    workingDir = repo
    commandLine(cargo, "build", "-p", "gahshomar-ffi", "--release", "--locked")
    inputs.dir(File(repo, "core/src")); inputs.dir(File(repo, "ffi/src")); inputs.file(File(repo, "Cargo.lock"))
    outputs.file(hostLib)
}

val bindings = tasks.register<Exec>("bindings") {
    description = "Generates the UniFFI Kotlin bindings."
    dependsOn(cargoHost)
    workingDir = repo
    commandLine(
        cargo, "run", "-q", "-p", "gahshomar-ffi", "--features", "cli", "--bin", "uniffi-bindgen", "--release", "--locked", "--",
        "generate", "--library", hostLib.path, "--language", "kotlin", "--no-format",
        "--config", File(repo, "ffi/uniffi.toml").path, "--out-dir", bindingsDir.get().asFile.path,
    )
    inputs.file(hostLib); inputs.file(File(repo, "ffi/uniffi.toml"))
    outputs.dir(bindingsDir)
}

val cargoNdk = tasks.register<Exec>("cargoNdk") {
    description = "Builds the core for Android (cargo-ndk)."
    workingDir = repo
    val args = mutableListOf(cargo, "ndk", "--platform", "26", "-o", jniDir.get().asFile.path)
    abis.forEach { args += listOf("-t", it) }
    args += listOf("build", "-p", "gahshomar-ffi", "--release", "--locked")
    commandLine(args)
    val ndk = androidComponents.sdkComponents.sdkDirectory.map { it.dir("ndk/$ndkVer").asFile.path }
    // Reproducible (F-Droid checks that its build matches ours byte for byte): no build paths
    // in the libraries, wherever the source and the cargo home are.
    environment("RUSTFLAGS", "--remap-path-prefix=${repo.path}=/src --remap-path-prefix=$cargoHome=/cargo")
    environment("PATH", "$cargoHome/bin${File.pathSeparator}${System.getenv("PATH")}")
    doFirst { environment("ANDROID_NDK_HOME", ndk.get()) }
    inputs.dir(File(repo, "core/src")); inputs.dir(File(repo, "ffi/src")); inputs.file(File(repo, "Cargo.lock"))
    inputs.property("abis", abis)
    outputs.dir(jniDir)
}

android {
    namespace = "org.gahshomar.shared"
    compileSdk = 37
    compileSdkMinor = 2
    ndkVersion = ndkVer
    defaultConfig {
        minSdk = 26
        consumerProguardFiles("consumer-rules.pro")
    }
    sourceSets["main"].kotlin.directories += "build/generated/uniffi/kotlin"
    sourceSets["main"].jniLibs.directories += "build/rustJniLibs"
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testOptions { unitTests.all { it.systemProperty("jna.library.path", hostLib.parentFile.path) } }
}

tasks.named("preBuild") { dependsOn(bindings, cargoNdk) }

dependencies {
    api("${libs.jna.aar.get()}@aar")
    implementation(libs.core.ktx)
    testImplementation(libs.junit)
    testImplementation(libs.jna.jar)
}
