#!/usr/bin/env python3
"""Fix the Android build files of this project (AGP / Gradle / Java / SDK paths).

Run it from the project root:

    cd C:\\Users\\adars\\Downloads\\zomato-clone
    python scripts\\fix_android_build.py

Why: an old `android/settings.gradle` (or `build.gradle`) from a previous zip can
pin an Android Gradle Plugin that Flutter no longer supports, which fails with
"Your project's Android Gradle Plugin version (8.9.1) is lower than Flutter's
minimum supported version".

This script overwrites the four Gradle files with known-good ones, auto-detects
your Flutter SDK and Android SDK, and writes `local.properties`.
Re-run it any time — it is idempotent.
"""
from __future__ import annotations

import os
import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID = ROOT / "mobile" / "android"

AGP_VERSION = "8.13.2"
KOTLIN_VERSION = "2.2.20"
GRADLE_VERSION = "8.14"

SETTINGS_GRADLE = """pluginManagement {
    def flutterSdkPath = {
        def properties = new Properties()
        file("local.properties").withInputStream { properties.load(it) }
        def flutterSdkPath = properties.getProperty("flutter.sdk")
        assert flutterSdkPath != null, "flutter.sdk not set in local.properties"
        return flutterSdkPath
    }()

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id "dev.flutter.flutter-plugin-loader" version "1.0.0"
    id "com.android.application" version "__AGP__" apply false
    id "org.jetbrains.kotlin.android" version "__KOTLIN__" apply false
}

include ":app"
""".replace("__AGP__", AGP_VERSION).replace("__KOTLIN__", KOTLIN_VERSION)

BUILD_GRADLE = """allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.buildDir = "../build"
subprojects {
    project.buildDir = "${rootProject.buildDir}/${project.name}"
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register("clean", Delete) {
    delete rootProject.buildDir
}
"""

APP_BUILD_GRADLE = """plugins {
    id "com.android.application"
    id "kotlin-android"
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin
    // Gradle plugins.
    id "dev.flutter.flutter-gradle-plugin"
}

android {
    namespace = "com.zomatoclone.zomato_clone"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.zomatoclone.zomato_clone"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // Signed with the debug keys so `flutter run --release` works out of
            // the box. Replace with your own keystore before publishing.
            signingConfig = signingConfigs.debug
        }
    }
}

flutter {
    source = "../.."
}
"""

WRAPPER = """distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
distributionUrl=https\\://services.gradle.org/distributions/gradle-__VERSION__-all.zip
""".replace("__VERSION__", GRADLE_VERSION)


def find_flutter_sdk() -> str | None:
    exe = shutil.which("flutter")
    if exe:
        return str(pathlib.Path(exe).resolve().parent.parent)
    hint = os.environ.get("FLUTTER_ROOT")
    if hint and pathlib.Path(hint).is_dir():
        return hint
    return None


def find_android_sdk() -> str | None:
    for key in ("ANDROID_HOME", "ANDROID_SDK_ROOT"):
        value = os.environ.get(key)
        if value and pathlib.Path(value).is_dir():
            return value
    local = os.environ.get("LOCALAPPDATA")
    if local:
        guess = pathlib.Path(local) / "Android" / "Sdk"
        if guess.is_dir():
            return str(guess)
    return None


def gradle_path(path: str) -> str:
    """Gradle properties need Windows paths with forward slashes."""
    return path.replace("\\", "/")


def main() -> int:
    if not ANDROID.is_dir():
        print(f"!! {ANDROID} not found — run this from the project root.")
        return 1

    (ANDROID / "settings.gradle").write_text(SETTINGS_GRADLE, encoding="utf-8")
    (ANDROID / "build.gradle").write_text(BUILD_GRADLE, encoding="utf-8")
    (ANDROID / "app" / "build.gradle").write_text(APP_BUILD_GRADLE, encoding="utf-8")
    (ANDROID / "gradle" / "wrapper" / "gradle-wrapper.properties").write_text(
        WRAPPER, encoding="utf-8"
    )
    print(f"ok  settings.gradle            (AGP {AGP_VERSION}, Kotlin {KOTLIN_VERSION})")
    print(f"ok  build.gradle")
    print(f"ok  app/build.gradle           (Java 17)")
    print(f"ok  gradle-wrapper.properties  (Gradle {GRADLE_VERSION})")

    flutter_sdk = find_flutter_sdk()
    android_sdk = find_android_sdk()
    lines = []
    if flutter_sdk:
        lines.append(f"flutter.sdk={gradle_path(flutter_sdk)}")
        print(f"ok  flutter.sdk = {flutter_sdk}")
    else:
        print("!! Flutter SDK not found on PATH — add:flutter.sdk=<path> to "
              "mobile/android/local.properties by hand")
    if android_sdk:
        lines.append(f"sdk.dir={gradle_path(android_sdk)}")
        print(f"ok  sdk.dir     = {android_sdk}")
    else:
        print("!! Android SDK not found — set ANDROID_HOME or install via Android Studio")

    if lines:
        (ANDROID / "local.properties").write_text("\n".join(lines) + "\n", encoding="utf-8")
        print("ok  local.properties written")

    # Sanity: stale AGP numbers anywhere else?
    stale = []
    for path in ANDROID.rglob("*.gradle"):
        # `rglob("*.gradle")` also matches the `.gradle` cache *directory*.
        if not path.is_file() or ".gradle" in path.parts:
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        for match in re.finditer(r"com\.android\.tools\.build:gradle:([\d.]+)", text):
            stale.append((path, match.group(1)))
    if stale:
        print("!! still pinned elsewhere (delete those lines):")
        for path, version in stale:
            print(f"   {path}: {version}")

    print("\nNext:")
    print("  cd mobile")
    print("  flutter clean")
    print("  flutter pub get")
    print("  flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1")
    print("\nIf Flutter still validates the Gradle version, add "
          "--android-skip-build-dependency-validation to the run command.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
