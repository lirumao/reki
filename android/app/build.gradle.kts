plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cn.lirumao.reki"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "cn.lirumao.reki"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Flutter adds up to 4000 for ABI-specific APKs.
        versionCode = System.getenv("GITHUB_RUN_NUMBER")?.toInt()?.let {
            Math.multiplyExact(it, 10000)
        } ?: flutter.versionCode
        versionName = flutter.versionName
    }

    val hasKey = !System.getenv("REKI_KEYSTORE").isNullOrBlank()
    val preview = !hasKey && System.getenv("GITHUB_ACTIONS") == "true" &&
        System.getenv("GITHUB_REF_TYPE") != "tag"
    if (!hasKey && !preview) {
        tasks.matching { it.name == "preReleaseBuild" }.configureEach {
            doFirst { error("Release builds require the production keystore") }
        }
    }
    if (hasKey) {
        signingConfigs.create("production") {
            storeFile = file(System.getenv("REKI_KEYSTORE"))
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
    buildTypes {
        debug { applicationIdSuffix = ".debug" }
        release {
            if (hasKey) {
                signingConfig = signingConfigs.getByName("production")
            } else if (preview) {
                signingConfig = signingConfigs.getByName("debug")
                applicationIdSuffix = ".test.preview12"
                versionNameSuffix = "-test"
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
