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
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
    id("org.gradle.toolchains.foojay-resolver-convention") version "0.8.0"
}

include(":app")

// integration_test is a dev_dependency but its Android plugin class is referenced in
// GeneratedPluginRegistrant.java — include it as a compileOnly project so the build succeeds.
val flutterSdkForIntTest: String = run {
    val props = java.util.Properties()
    file("local.properties").inputStream().use { props.load(it) }
    props.getProperty("flutter.sdk") ?: error("flutter.sdk not set in local.properties")
}
include(":integration_test")
project(":integration_test").projectDir = file("$flutterSdkForIntTest/packages/integration_test/android")
