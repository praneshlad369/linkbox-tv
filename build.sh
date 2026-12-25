#!/bin/bash
# Tests the app and builds LinkBoxTV.apk. Needs Flutter and the Android SDK.
set -euo pipefail
cd "$(dirname "$0")"
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
cp build/app/outputs/flutter-apk/app-release.apk LinkBoxTV.apk
echo "Built LinkBoxTV.apk"
