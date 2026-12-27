import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

android {
    namespace = "com.readytonavigate.app"
    compileSdk = 37
    val localNdkProps = Properties()
    val localNdkPropsFile = rootProject.file("local.properties")
    if (localNdkPropsFile.exists()) {
        localNdkProps.load(localNdkPropsFile.inputStream())
    }
    ndkVersion = localNdkProps.getProperty("NDK_VERSION") ?: flutter.ndkVersion

    val isReleaseTask = gradle.startParameter.taskNames.any { taskName ->
        (taskName.contains("Release", ignoreCase = true) &&
            !taskName.contains("UnitTest", ignoreCase = true) &&
            !taskName.contains("Lint", ignoreCase = true)) ||
            taskName.equals("build", ignoreCase = true) ||
            taskName.endsWith(":build", ignoreCase = true)
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Application ID migrated to READY TO NAVIGATE official identity
        applicationId = "com.readytonavigate.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Securely inject Google Maps API Key via local.properties or environment variable
        val localProperties = Properties()
        val localPropertiesFile = rootProject.file("local.properties")
        if (localPropertiesFile.exists()) {
            localProperties.load(localPropertiesFile.inputStream())
        }
        val placeholderMapsKey = "AIzaSyD_PLACEHOLDER_RESTRICTED_KEY_HERE"
        val mapsApiKey: String = localProperties.getProperty("MAPS_API_KEY")
            ?: System.getenv("GOOGLE_MAPS_API_KEY")
            ?: placeholderMapsKey
        if (isReleaseTask && (mapsApiKey.isBlank() || mapsApiKey == placeholderMapsKey)) {
            throw GradleException(
                "MAPS_API_KEY is missing or using placeholder in release build. " +
                    "Configure MAPS_API_KEY in android/local.properties or GOOGLE_MAPS_API_KEY."
            )
        }
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
    }

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(keystorePropertiesFile.inputStream())
    }
    val releaseStorePath = keystoreProperties.getProperty("storeFile")
        ?: System.getenv("KEYSTORE_PATH")
    val releaseStorePassword = keystoreProperties.getProperty("storePassword")
        ?: System.getenv("KEYSTORE_PASSWORD")
    val releaseKeyAlias = keystoreProperties.getProperty("keyAlias")
        ?: System.getenv("KEY_ALIAS")
    val releaseKeyPassword = keystoreProperties.getProperty("keyPassword")
        ?: System.getenv("KEY_PASSWORD")
    val releaseStoreFile = releaseStorePath?.takeIf { it.isNotBlank() }?.let { rootProject.file(it) }
    val hasReleaseSigning = releaseStoreFile != null &&
        releaseStoreFile.exists() &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank()

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            configure<com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension> {
                mappingFileUploadEnabled = false
            }
        }
        release {
            if (isReleaseTask && !hasReleaseSigning) {
                throw GradleException(
                    "Release signing configuration is missing or incomplete. " +
                        "Configure storeFile, storePassword, keyAlias, and keyPassword in " +
                        "android/key.properties (with an existing keystore file) or via " +
                        "KEYSTORE_PATH, KEYSTORE_PASSWORD, KEY_ALIAS, and KEY_PASSWORD."
                )
            }
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    gradle.taskGraph.whenReady {
        val runsReleasePackaging = allTasks.any { task ->
            task.project == project &&
                (task.name.equals("assembleRelease", ignoreCase = true) ||
                    task.name.equals("bundleRelease", ignoreCase = true) ||
                    task.name.equals("packageReleaseBundle", ignoreCase = true))
        }
        if (runsReleasePackaging && !hasReleaseSigning) {
            throw GradleException(
                "Release signing configuration is missing or incomplete. " +
                    "Configure storeFile, storePassword, keyAlias, and keyPassword in " +
                    "android/key.properties (with an existing keystore file) or via " +
                    "KEYSTORE_PATH, KEYSTORE_PASSWORD, KEY_ALIAS, and KEY_PASSWORD."
            )
        }
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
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
    implementation("com.google.android.gms:play-services-location:21.3.0")
    testImplementation("junit:junit:4.13.2")
}
