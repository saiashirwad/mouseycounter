#!/usr/bin/env bash
set -euo pipefail

CERT_NAME="${1:-MouseyCounter Local}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
WORK_DIR="$(mktemp -d)"
P12_PASSWORD="mouseycounter-local"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

if security find-certificate -c "$CERT_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Certificate already exists: $CERT_NAME"
  security find-identity -v -p codesigning | grep -F "$CERT_NAME" || true
  exit 0
fi

cat > "$WORK_DIR/cert.conf" <<CONF
[ req ]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn
x509_extensions = ext

[ dn ]
CN = $CERT_NAME

[ ext ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
CONF

openssl req \
  -new \
  -newkey rsa:2048 \
  -x509 \
  -days 3650 \
  -nodes \
  -config "$WORK_DIR/cert.conf" \
  -keyout "$WORK_DIR/cert.key" \
  -out "$WORK_DIR/cert.crt" >/dev/null 2>&1

# Use `-legacy` for compatibility with macOS `security import`.
openssl pkcs12 \
  -export \
  -legacy \
  -name "$CERT_NAME" \
  -inkey "$WORK_DIR/cert.key" \
  -in "$WORK_DIR/cert.crt" \
  -out "$WORK_DIR/cert.p12" \
  -passout "pass:$P12_PASSWORD" >/dev/null 2>&1

security import "$WORK_DIR/cert.p12" \
  -k "$KEYCHAIN" \
  -P "$P12_PASSWORD" \
  -T /usr/bin/codesign >/dev/null

# Let codesign access the imported private key without a GUI prompt on each build.
security set-key-partition-list \
  -S apple-tool:,apple:,codesign: \
  -s \
  -k "$(security find-generic-password -wa login 2>/dev/null || true)" \
  "$KEYCHAIN" >/dev/null 2>&1 || true

# Trust the self-signed certificate for code signing. This may prompt for your password.
security add-trusted-cert \
  -d \
  -r trustRoot \
  -p codeSign \
  -k "$KEYCHAIN" \
  "$WORK_DIR/cert.crt" >/dev/null 2>&1 || true

echo "Created local code-signing certificate: $CERT_NAME"
echo
security find-identity -v -p codesigning | grep -F "$CERT_NAME" || {
  echo "Note: certificate was imported, but it did not appear in codesigning identities yet."
  echo "Try opening Keychain Access once, or run: security find-identity -v -p codesigning"
}
echo
echo "Now install with:"
echo "  SIGN_IDENTITY=\"$CERT_NAME\" ./scripts/install-app.sh"
