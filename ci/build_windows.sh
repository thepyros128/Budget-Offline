#!/usr/bin/env bash
# Fabrication Windows : version PC synchronisée puis version PC hors ligne, + installateurs ; journal dans ci-out/.
set -u
mkdir -p ci-out
LOG=ci-out/windows.log
SUM=ci-out/summary.txt
: > "$LOG"; : > "$SUM"
FAILED=0
step() {
  local name="$1"; shift
  if [ "$FAILED" = 1 ]; then echo "SKIP $name" >> "$SUM"; return; fi
  echo "################ $name" >> "$LOG"
  if "$@" >> "$LOG" 2>&1; then echo "OK   $name" >> "$SUM"; else echo "FAIL $name" >> "$SUM"; FAILED=1; fi
}
copy_runtime() {
  # bibliothèques Visual C++ à côté du programme (PC sans « Visual C++ Redistributable »)
  local out=build/windows/x64/runner/Release
  for f in msvcp140.dll vcruntime140.dll vcruntime140_1.dll; do
    cp "/c/Windows/System32/$f" "$out/" || return 1
  done
  ls -la "$out"
}
make_setup() {
  local iscc="/c/Program Files (x86)/Inno Setup 6/ISCC.exe"
  if [ ! -f "$iscc" ]; then choco install innosetup -y --no-progress || return 1; fi
  ls "/c/Program Files (x86)/Inno Setup 6/Languages/" | head -50
  export APP_VERSION
  APP_VERSION=$(grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//')
  "$iscc" "$1"
}
offline_build() {
  # même code, interrupteur « hors ligne », nom de l'ancien logiciel (NihoulTaktziv.exe)
  rm -rf build/windows
  WIN_NAME=NihoulTaktziv python tool/patch_windows.py &&
  flutter build windows --release --dart-define=OFFLINE=true
}
smoke_offline() {
  # lance le vrai programme hors ligne avec une ancienne base (fixture) et vérifie la reprise
  local tmp; tmp=$(mktemp -d)
  mkdir -p "$tmp/NihoulTaktziv"
  cp test/fixtures/ancien_v6.db "$tmp/NihoulTaktziv/budget.db"
  local out="$APPDATA/Nihoul/NihoulTaktziv/budget.json"
  rm -f "$out"
  LOCALAPPDATA="$(cygpath -w "$tmp")" ./build/windows/x64/runner/Release/NihoulTaktziv.exe &
  for i in $(seq 1 40); do [ -f "$out" ] && grep -q '"legacyImport":"done' "$out" && break; sleep 2; done
  sleep 6
  powershell -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; \$b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; \$i=New-Object System.Drawing.Bitmap \$b.Width,\$b.Height; \$g=[System.Drawing.Graphics]::FromImage(\$i); \$g.CopyFromScreen(\$b.Location,[System.Drawing.Point]::Empty,\$b.Size); \$i.Save('ci-out\\hors-ligne.png')" || true
  taskkill //F //IM NihoulTaktziv.exe || true
  ls -la "$(dirname "$out")" || true
  grep -o '"legacyImport":"[^"]*"' "$out" && grep -q 'old_item_' "$out" && grep -q 'store_old_' "$out" && grep -q '"legacyImport":"done' "$out"
}
flutter --version >> "$LOG" 2>&1
step "flutter create" flutter create --platforms=android,windows --org com.nihoul --project-name budget_mobile .
rm -f test/widget_test.dart
step "pub get" flutter pub get
step "patch windows" python tool/patch_windows.py
step "icones" dart run flutter_launcher_icons
step "build windows" flutter build windows --release
step "runtime" copy_runtime
step "installateur" make_setup ci/online_setup.iss
step "build windows hors ligne" offline_build
step "runtime hors ligne" copy_runtime
step "essai reprise hors ligne" smoke_offline
step "installateur hors ligne" make_setup ci/offline_setup.iss
ls -la ci-out >> "$LOG" 2>&1
echo "$FAILED" > ci-out/failed
cat "$SUM"
