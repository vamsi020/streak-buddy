pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        maven {
            url = uri("gradle/patches")
        }
        google()
        mavenCentral()
        gradlePluginPortal()
    }

    resolutionStrategy {
        eachPlugin {
            val androidPluginIds = setOf(
                    "com.android.application",
                    "com.android.library",
                    "com.android.test",
                    "com.android.dynamic-feature",
                    "com.android.asset-pack",
                    "com.android.fused-library",
                )
            if (requested.id.id in androidPluginIds) {
                if (
                    requested.id.id == "com.android.application" &&
                        requested.version != null &&
                        requested.version != "9.3.1"
                ) {
                    throw GradleException(
                        "Update the patched AGP POM and Flutter AGP property together with the application AGP version."
                    )
                }
                // All AGP plugins share one classpath; route every plugin ID through
                // the same patched transitive graph, including Flutter plugin projects.
                useModule("com.streakbuddy.build:patched-agp:9.3.1")
            }
        }
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
