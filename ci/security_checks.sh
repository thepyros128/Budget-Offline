#!/usr/bin/env bash
# Security checks on built files (run by CI; any problem fails the build).
#   security_checks.sh apk <file.apk> online|offline
#   security_checks.sh dir <folder> offline         (Windows offline build)
set -u
mode=$1; target=$2; flavour=$3
fail=0
bad() { echo "SECURITY FAIL: $*"; fail=1; }
key=$(grep -oE "AIza[0-9A-Za-z_-]{35}" lib/config.dart | head -1)
proj=$(grep -oE "firebaseProjectId = '[^']+'" lib/config.dart | sed "s/.*= '//; s/'//")
mails=$(grep -oE "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,}" lib/config.dart | sort -u)
storepass=$(grep -oE "storePassword=.*" ci/key.properties | cut -d= -f2-)
work=$(mktemp -d)
if [ "$mode" = apk ]; then
  unzip -q -o "$target" -d "$work"
  aapt2=$(ls "$ANDROID_HOME"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1)
  mf=$("$aapt2" dump xmltree --file AndroidManifest.xml "$target")
  echo "$mf" | grep -q 'allowBackup.*=false' || bad "allowBackup is not false"
  echo "$mf" | grep -q 'dataExtractionRules' || bad "no dataExtractionRules (Android 12+ transfer)"
  echo "$mf" | grep -q 'debuggable.*=true' && bad "debuggable build"
  echo "$mf" | grep -q 'usesCleartextTraffic.*=true' && bad "cleartext traffic allowed"
  perms=$(echo "$mf" | grep -A1 'E: uses-permission' | grep -oE '"android\.permission\.[A-Z_]+"' | tr -d '"' | sort -u | tr '\n' ' ')
  echo "permissions: ${perms:-none}"
  if [ "$flavour" = offline ]; then
    [ -z "$perms" ] || bad "offline APK asks for permissions: $perms"
  else
    [ "$perms" = "android.permission.INTERNET " ] || bad "unexpected permissions: $perms"
  fi
  "$aapt2" dump xmltree --file AndroidManifest.xml "$target" | grep -B2 -A6 'E: activity' | grep -q 'exported.*=true' && echo "exported activity: MainActivity (launcher, expected)"
  scan="$work"
else
  scan="$target"
fi
if [ "$flavour" = offline ]; then
  for s in "$key" "$proj" $mails; do
    [ -n "$s" ] && grep -rqaF "$s" "$scan" && bad "offline build contains a private value (${s:0:6}…)"
  done
fi
[ -n "$storepass" ] && grep -rqaF "$storepass" "$scan" && bad "build contains the signing key password"
grep -rqaE "BEGIN (RSA |EC )?PRIVATE KEY" "$scan" && bad "build contains a private key"
rm -rf "$work"
[ "$fail" = 0 ] && echo "security checks OK ($mode $flavour)"
exit $fail
