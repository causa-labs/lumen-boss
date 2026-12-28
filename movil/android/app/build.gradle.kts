import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.causalabs.lumenboss"
    compileSdk = 36 // Android 16, lo que pide Google Play
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.causalabs.lumenboss"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appName"] = "Lumen Boss"
    }

    // Un solo APK para celulares de 32 y 64 bits. Las bibliotecas van comprimidas porque Cloudflare Pages
    // no acepta archivos de más de 25 MB.
    packaging { jniLibs { useLegacyPackaging = true; excludes += "lib/x86/**" } }

    // The release key lives outside git: android/key.properties (see tools/crear-llave.ps1). Without it the APK is
    // signed with the debug key, which is fine for trying it out and is refused by tools/publicar.mjs.
    val keyFile = rootProject.file("key.properties")
    val key = Properties().apply { if (keyFile.exists()) keyFile.reader(Charsets.UTF_8).use { load(it) } }
    signingConfigs {
        if (keyFile.exists()) create("release") {
            storeFile = file(key.getProperty("storeFile"))
            storePassword = key.getProperty("storePassword")
            keyAlias = key.getProperty("keyAlias")
            keyPassword = key.getProperty("keyPassword")
        }
    }

    // Debug and profile builds are the test app: "Lumen Boss Dev" installs next to the real one.
    buildTypes {
        listOf("debug", "profile").forEach {
            maybeCreate(it).apply {
                applicationIdSuffix = ".dev"
                versionNameSuffix = "-dev"
                manifestPlaceholders["appName"] = "Lumen Boss Dev"
            }
        }
        release {
            signingConfig = signingConfigs.getByName(if (keyFile.exists()) "release" else "debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // CameraX: la cámara y la puerta a Camera2 para leer obturador, ISO y apertura de cada cuadro
    val camerax = "1.4.2"
    implementation("androidx.camera:camera-core:$camerax")
    implementation("androidx.camera:camera-camera2:$camerax")
    implementation("androidx.camera:camera-lifecycle:$camerax")
    implementation("androidx.camera:camera-view:$camerax")
}

apply(from = "compat.gradle")
