#!/usr/bin/env bash
# Usage: bash ci/prepare.sh <android|windows|web>
set -e
platform="$1"

cp -r lib /tmp/lib_backup
cp -r assets /tmp/assets_backup
cp -r ci /tmp/ci_backup
cp pubspec.yaml /tmp/pubspec_backup.yaml
cp installer.iss /tmp/installer_backup.iss 2>/dev/null || true

flutter create --platforms="$platform" --org com.maktabati --project-name smart_book_library .

rm -rf lib assets ci
cp -r /tmp/lib_backup lib
cp -r /tmp/assets_backup assets
cp -r /tmp/ci_backup ci
cp /tmp/pubspec_backup.yaml pubspec.yaml
rm -rf test

if [ "$platform" = "android" ]; then
  M=android/app/src/main/AndroidManifest.xml
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.CAMERA"/>\n    <application#' $M
  sed -i 's/android:label="[^"]*"/android:label="Smart Book Library"/' $M || true
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/' android/app/build.gradle.kts || true
  sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/' android/app/build.gradle || true
  sed -i '/^android {/a\    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }' android/app/build.gradle.kts || true
  sed -i '/^android {/a\    lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }' android/app/build.gradle || true
fi

if [ "$platform" = "windows" ]; then
  sed -i 's/L"smart_book_library"/L"Smart Book Library"/' windows/runner/main.cpp || true
fi

flutter pub get
dart run flutter_launcher_icons -f "ci/icons_$platform.yaml"
