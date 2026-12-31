plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

group = "org.engineering4sport.cm4s.streaming"
version = "0.1.0"

repositories {
    google()
    mavenCentral()
    maven { url = uri("https://jitpack.io") }
}

android {
    namespace = "org.engineering4sport.cm4s.streaming"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        minSdk = 24
    }
}

dependencies {
    // RootEncoder (pedroSG94) for hardware MediaCodec RTMP/RTMPS streaming and OpenGL ES filters
    // v2.8.2+ includes multi-address TCP connect fallback (broken IPv6 -> IPv4) while preserving RTMPS TLS SNI
    // and removes legacy unsafe TrustManager classes.
    implementation("com.github.pedroSG94.RootEncoder:library:2.8.2")

    // Kotlin Coroutines & AndroidX Lifecycle
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.6.2")

    // JSON serialization
    implementation("com.google.code.gson:gson:2.10.1")
}
