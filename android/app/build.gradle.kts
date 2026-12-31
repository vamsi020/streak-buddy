plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.streakbuddy.streak_buddy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.streakbuddy.streak_buddy"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Release output stays unsigned unless every trusted CI signing property is present.
            val signingPropertyNames = listOf(
                "androidReleaseStoreFile",
                "androidReleaseStorePassword",
                "androidReleaseKeyAlias",
                "androidReleaseKeyPassword",
            )
            val signingProperties = signingPropertyNames.associateWith { name ->
                providers.gradleProperty(name).orNull?.takeIf(String::isNotBlank)
            }
            val suppliedSigningProperties = signingProperties.values.count { it != null }

            if (suppliedSigningProperties != 0 && suppliedSigningProperties != signingPropertyNames.size) {
                throw GradleException(
                    "Android release signing requires all four androidRelease* properties; " +
                        "no signing values were printed."
                )
            }

            if (suppliedSigningProperties == signingPropertyNames.size) {
                val storeFile = file(checkNotNull(signingProperties["androidReleaseStoreFile"]))
                if (!storeFile.isFile) {
                    throw GradleException(
                        "Android release signing keystore file is missing; signing values were not printed."
                    )
                }

                signingConfig = signingConfigs.create("trustedCiRelease") {
                    this.storeFile = storeFile
                    storePassword = checkNotNull(signingProperties["androidReleaseStorePassword"])
                    keyAlias = checkNotNull(signingProperties["androidReleaseKeyAlias"])
                    keyPassword = checkNotNull(signingProperties["androidReleaseKeyPassword"])
                }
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
