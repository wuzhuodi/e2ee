import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val releaseStoreFile =
    keystoreProperties.getProperty("storeFile")?.trim()
        ?: System.getenv("ANDROID_KEYSTORE_PATH")?.trim()
val releaseStorePassword =
    keystoreProperties.getProperty("storePassword")?.trim()
        ?: System.getenv("ANDROID_KEYSTORE_PASSWORD")?.trim()
val releaseKeyAlias =
    keystoreProperties.getProperty("keyAlias")?.trim()
        ?: System.getenv("ANDROID_KEY_ALIAS")?.trim()
val releaseKeyPassword =
    keystoreProperties.getProperty("keyPassword")?.trim()
        ?: System.getenv("ANDROID_KEY_PASSWORD")?.trim()

if (keystorePropertiesFile.exists()) {
    val missing = mutableListOf<String>()
    if (releaseStoreFile.isNullOrBlank()) missing.add("storeFile")
    if (releaseStorePassword.isNullOrBlank()) missing.add("storePassword")
    if (releaseKeyAlias.isNullOrBlank()) missing.add("keyAlias")
    if (releaseKeyPassword.isNullOrBlank()) missing.add("keyPassword")
    if (missing.isNotEmpty()) {
        throw GradleException(
            "android/key.properties 缺少必填字段: ${missing.joinToString(", ")}"
        )
    }
}

val hasReleaseKeystore =
    !releaseStoreFile.isNullOrBlank() &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank()

val allowDebugSigningFallback =
    System.getenv("ALLOW_DEBUG_SIGNING_FOR_CI")?.equals("true", ignoreCase = true) == true
val isReleaseBuildRequested =
    gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }

if (isReleaseBuildRequested && !hasReleaseKeystore && !allowDebugSigningFallback) {
    throw GradleException(
        "未检测到 Android 正式发布签名配置（key.properties 或 ANDROID_KEYSTORE_* 环境变量）。" +
            "请先配置正式签名密钥库；若仅用于测试预发布流水线，请显式设置 ALLOW_DEBUG_SIGNING_FOR_CI=true。"
    )
}

android {
    namespace = "io.github.wuzhuodi.e2ee"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.wuzhuodi.e2ee"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    packaging {
        jniLibs {
            // 排除仅桌面端 sqflite_common_ffi 带来的冗余 libsqlite3.so（移动端使用 libsqlcipher.so）
            excludes += listOf("**/libsqlite3.so")
            // GitHub Release 直装 APK 压缩 .so，可再减小约 50% 安装包体积
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // 若配置了正式发布签名则使用正式签名；仅当显式设置 ALLOW_DEBUG_SIGNING_FOR_CI=true 时允许回退 debug 签名
            signingConfig =
                if (hasReleaseKeystore) {
                    signingConfigs.getByName("release")
                } else if (allowDebugSigningFallback) {
                    logger.warn("WARNING: Using debug signing config for release build because ALLOW_DEBUG_SIGNING_FOR_CI=true")
                    signingConfigs.getByName("debug")
                } else {
                    null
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.biometric:biometric:1.1.0")
}
