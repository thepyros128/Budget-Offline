#!/usr/bin/env bash
# Fabrication Android complète ; écrit un journal lisible dans ci-out/.
set -u
mkdir -p ci-out
LOG=ci-out/android.log
SUM=ci-out/summary.txt
: > "$LOG"; : > "$SUM"
FAILED=0
step() {
  local name="$1"; shift
  if [ "$FAILED" = 1 ]; then echo "SKIP $name" >> "$SUM"; return; fi
  echo "################ $name" >> "$LOG"
  if "$@" >> "$LOG" 2>&1; then echo "OK   $name" >> "$SUM"; else echo "FAIL $name" >> "$SUM"; FAILED=1; fi
}
flutter --version >> "$LOG" 2>&1
bash ci/check_firebase.sh >> "$LOG" 2>&1 || true
step "flutter create" flutter create --platforms=android,windows --org com.nihoul --project-name budget_mobile .
rm -f test/widget_test.dart
step "pub get" flutter pub get
step "patch android" python3 tool/patch_android.py
step "icones" dart run flutter_launcher_icons
step "analyze" flutter analyze --no-fatal-infos --no-fatal-warnings
step "tests" flutter test
step "build apk" flutter build apk --release --build-number="${GITHUB_RUN_NUMBER:-1}"
if [ "$FAILED" = 0 ]; then
  cp build/app/outputs/flutter-apk/app-release.apk /tmp/app-release.apk
fi
# Version hors ligne (à donner à des amis) : sans compte, sans Internet, sans prénoms
step "patch offline" python3 tool/patch_android.py --offline
step "tests offline" flutter test --dart-define=OFFLINE=true test/offline_test.dart
step "build apk offline" flutter build apk --release --dart-define=OFFLINE=true --build-number="${GITHUB_RUN_NUMBER:-1}"
if [ "$FAILED" = 0 ]; then
  cp build/app/outputs/flutter-apk/app-release.apk /tmp/app-offline.apk
  grep -c "INTERNET" android/app/src/main/AndroidManifest.xml >> "$LOG" || true
  grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//' > /tmp/app-version.txt
fi
echo "$FAILED" > ci-out/failed
cat "$SUM"
