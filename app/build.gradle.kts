plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose") }
android {
    namespace = "app.shinobu.mesh"
    compileSdk = 36
    defaultConfig {
        applicationId = "app.shinobu.mesh"
        minSdk = 26; targetSdk = 36; versionCode = 7; versionName = "0.4.3"
        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true; buildConfig = true }
    // The optional wallet's Helius key, only when asked for: -PheliusKeyFile=<a file holding the key>. It ends up in the
    // app (anyone with the app can take it out: the owner's choice, 2026-11-26), never in the code: BuildConfig is
    // generated under build/, which git never takes. Without it the app has no wallet (Here.payments is false).
    defaultConfig { buildConfigField("String", "HELIUS_KEY", "\"${heliusKey()}\"") }
    // The wallet core's library, only when asked for: -PwalletLib=<libshinobu_wallet.so for arm64>, built from
    // Shinobu-wallet-core with JNI and without the test route (a test build is refused). Copied under build/.
    sourceSets["main"].jniLibs.srcDir(layout.buildDirectory.dir("generated/walletLib"))
    // Native libraries compressed inside the APK: the file people share offline (Quick Share, Bluetooth) is much smaller.
    packaging { jniLibs { useLegacyPackaging = true } }
}
kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }
dependencies {
    implementation("com.google.android.gms:play-services-nearby:19.3.0")
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.18.1") // on-device AI (Gemma 4); needs Kotlin 2.4
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("com.google.zxing:core:3.5.3") // invite QR codes, offline
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0") // scan invite QR codes; Google's scanner UI, no camera permission
    implementation("org.maplibre.gl:android-sdk:12.3.1") // offline street maps (OpenFreeMap)
    implementation("com.squareup.okhttp3:okhttp:4.12.0") // MapLibre's HTTP client: User-Agent and 4-connection limit
    implementation("info.guardianproject:tor-android:0.4.9.14") // Tor inside the app, for "Connect through Tor" (BSD)
    implementation("org.bouncycastle:bcprov-jdk18on:1.80.2") // ML-KEM-768 for post-quantum keys: Android has none of its own (MIT-style)
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303") // Android's org.json is only a stub in unit tests
}

// tor-android declares it must be compiled against API 37.1, which this AGP can't name yet. It runs on API 24+, and
// nothing here uses API 37, so that compile-time check is skipped. Remove this when compileSdk can be 37.1.
tasks.matching { it.name.startsWith("check") && it.name.endsWith("AarMetadata") }.configureEach { enabled = false }

/** The Helius key from -PheliusKeyFile: one key of letters, digits and dashes; "" when not asked for. Never printed. */
fun heliusKey(): String {
    val f = providers.gradleProperty("heliusKeyFile").orNull?.let { rootProject.file(it) } ?: return ""
    check(f.isFile) { "-PheliusKeyFile: no such file" }
    val key = f.readText().removeSuffix("\n").removeSuffix("\r")
    check(key.length in 20..80 && key.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' }) { "-PheliusKeyFile does not hold one key" }
    return key
}

// The wallet core's library into the app (-PwalletLib), for arm64 phones (the emulator on an Apple Silicon Mac too).
val packWalletLib = tasks.register("packWalletLib") {
    val lib = providers.gradleProperty("walletLib").orNull?.let { rootProject.file(it) }
    val keyAsked = providers.gradleProperty("heliusKeyFile").isPresent
    val folder = layout.buildDirectory.dir("generated/walletLib").get().asFile
    val into = File(folder, "arm64-v8a")
    outputs.upToDateWhen { false }
    doLast {
        folder.deleteRecursively() // a build without -PwalletLib carries no library from an earlier build
        if (lib == null) { check(!keyAsked) { "-PheliusKeyFile without -PwalletLib: the wallet needs both" }; return@doLast }
        check(lib.isFile) { "-PwalletLib: no such file" }
        val bytes = lib.readBytes()
        // An ELF file, 64-bit, for AArch64: the phones this app packs it for.
        check(bytes.size > 20 && bytes[0] == 0x7F.toByte() && bytes[1] == 'E'.code.toByte() && bytes[2] == 'L'.code.toByte() && bytes[3] == 'F'.code.toByte()
            && bytes[4] == 2.toByte() && bytes[18] == 0xB7.toByte() && bytes[19] == 0.toByte()) { "-PwalletLib is not a 64-bit library for arm64 phones" }
        check(!String(bytes, Charsets.ISO_8859_1).contains("the test route reaches this Mac only")) { "-PwalletLib is a test build of the wallet core (it has the test route): not packed" }
        into.mkdirs(); File(into, "libshinobu_wallet.so").writeBytes(bytes)
        println("packed the wallet core for arm64: ${bytes.size} bytes")
    }
}
tasks.matching { it.name == "preBuild" }.configureEach { dependsOn(packWalletLib) }
