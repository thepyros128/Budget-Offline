#!/usr/bin/env bash
# Vérifie la configuration Firebase (sans rien modifier) ; résultat dans ci-out/firebase.txt
KEY=$(grep -oE "AIza[0-9A-Za-z_-]{35}" lib/config.dart | head -1)
PROJ=$(grep -oE "firebaseProjectId = '[^']+'" lib/config.dart | sed "s/.*= '//; s/'//")
OUT=ci-out/firebase.txt
{
  echo "== clé (createAuthUri)"
  curl -s -X POST "https://identitytoolkit.googleapis.com/v1/accounts:createAuthUri?key=$KEY" \
    -H 'Content-Type: application/json' -d '{"identifier":"x@example.com","continueUri":"http://localhost"}' | head -c 600; echo
  echo "== connexion e-mail activée ? (attendu: INVALID_LOGIN_CREDENTIALS ou EMAIL_NOT_FOUND ; mauvais: OPERATION_NOT_ALLOWED)"
  curl -s -X POST "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$KEY" \
    -H 'Content-Type: application/json' -d '{"email":"nobody-check@example.com","password":"wrong-password-1","returnSecureToken":true}' | head -c 600; echo
  echo "== Firestore sans connexion (attendu: 403 PERMISSION_DENIED ; 404 = base pas créée)"
  curl -s -w '\nHTTP %{http_code}\n' "https://firestore.googleapis.com/v1/projects/$PROJ/databases/(default)/documents/budgets/main/categories?pageSize=1" | head -c 800; echo
} > "$OUT" 2>&1
cat "$OUT"
