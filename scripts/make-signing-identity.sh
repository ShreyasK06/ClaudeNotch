#!/bin/bash
# Creates a local self-signed code-signing identity "Claude Notch Local Signing" in your login keychain.
#
# Why: macOS remembers Screen Recording / Accessibility grants by the app's code-signing identity.
# An ad-hoc signature is just a hash of the binary, so every rebuild looks like a brand-new app and
# macOS asks you to grant permission again. Signing every build with the same certificate keeps the
# identity stable, so you grant once. Safe to run repeatedly; build-app.sh runs it for you.
set -euo pipefail

NAME="${CLAUDENOTCH_SIGN_NAME:-Claude Notch Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "Identity \"$NAME\" already exists."
    exit 0
fi

WORK="$(mktemp -d)"
trap 'find "$WORK" -delete 2>/dev/null || true' EXIT
PASS="$(openssl rand -hex 16)"

cat > "$WORK/openssl.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/openssl.cnf" 2>/dev/null
# -legacy keeps the PKCS#12 readable by macOS's `security` on OpenSSL 3; fall back if unsupported.
openssl pkcs12 -export -legacy -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$PASS"

security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
echo "Created code-signing identity \"$NAME\" (valid 10 years, stays on this Mac)."
