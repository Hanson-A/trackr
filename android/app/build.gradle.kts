plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

android {
    namespace = "com.hanson.trackr"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.hanson.trackr"
        minSdk = 29
        targetSdk = 36
        versionCode = 5
        versionName = "0.5"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    // The exercise pictures are shared with the iPhone app.
    sourceSets["main"].assets.srcDir("../../Trackr/Exercises")
    buildTypes { release { ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a") } } }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    lint { checkReleaseBuilds = false }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        optIn.addAll("androidx.compose.material3.ExperimentalMaterial3Api", "androidx.compose.foundation.layout.ExperimentalLayoutApi")
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.10.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    // The see-through nav bar.
    implementation("dev.chrisbanes.haze:haze:1.6.10")
    // Google's barcode scanner screen. It needs no camera permission.
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    // The map under a run. The tiles come from OpenFreeMap, which needs no account.
    implementation("org.maplibre.gl:android-sdk-opengl:13.5.0")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
}
