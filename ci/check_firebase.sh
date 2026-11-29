#!/usr/bin/env bash
# Checks the Firebase configuration (changes nothing); result in ci-out/firebase.txt
KEY=$(grep -oE "AIza[0-9A-Za-z_-]{35}" lib/config.dart | head -1)
PROJ=$(grep -oE "firebaseProjectId = '[^']+'" lib/config.dart | sed "s/.*= '//; s/'//")
OUT=ci-out/firebase.txt
{
  echo "== key (createAuthUri)"
  curl -s -X POST "https://identitytoolkit.googleapis.com/v1/accounts:createAuthUri?key=$KEY" \
    -H 'Content-Type: application/json' -d '{"identifier":"x@example.com","continueUri":"http://localhost"}' | head -c 600; echo
  echo "== email sign-in enabled? (expected: INVALID_LOGIN_CREDENTIALS or EMAIL_NOT_FOUND; bad: OPERATION_NOT_ALLOWED)"
  curl -s -X POST "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$KEY" \
    -H 'Content-Type: application/json' -d '{"email":"nobody-check@example.com","password":"wrong-password-1","returnSecureToken":true}' | head -c 600; echo
  echo "== Firestore without sign-in (expected: 403 PERMISSION_DENIED; 404 = database not created)"
  curl -s -w '\nHTTP %{http_code}\n' "https://firestore.googleapis.com/v1/projects/$PROJ/databases/(default)/documents/budgets/main/categories?pageSize=1" | head -c 800; echo
} > "$OUT" 2>&1
cat "$OUT"
