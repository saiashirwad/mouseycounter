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

if security find-identity -v -p codesigning | grep -F "$CERT_NAME" >/dev/null 2>&1; then
  echo "Valid code-signing identity already exists: $CERT_NAME"
  security find-identity -v -p codesigning | grep -F "$CERT_NAME"
  exit 0
fi

if security find-certificate -c "$CERT_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Found an existing certificate named '$CERT_NAME', but it is not a valid code-signing identity."
  echo "Deleting it and recreating it. You may be prompted for your macOS password."
  security delete-certificate -c "$CERT_NAME" "$KEYCHAIN" >/dev/null 2>&1 || true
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
basicConstraints = critical, CA:true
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
# Trust the self-signed certificate for code signing. This may prompt for your password.
security add-trusted-cert \
  -d \
  -r trustRoot \
  -p codeSign \
  -k "$KEYCHAIN" \
  "$WORK_DIR/cert.crt"

echo "Created local code-signing certificate: $CERT_NAME"
echo
security find-identity -v -p codesigning | grep -F "$CERT_NAME" || {
  echo "ERROR: certificate was imported, but it is still not a valid codesigning identity."
  echo "Check Keychain Access > login > My Certificates and make sure '$CERT_NAME' has a private key and is trusted."
  exit 1
}
echo
echo "Now install with:"
echo "  SIGN_IDENTITY=\"$CERT_NAME\" ./scripts/install-app.sh"
