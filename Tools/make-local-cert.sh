#!/bin/bash
# Creates the self-signed "ClipNest Local Signing" code signing identity in the
# login keychain. ClipNest's build.sh uses it automatically, so the app keeps the same
# signature across rebuilds and macOS keeps its Accessibility permission.
# The certificate is only for builds on this Mac; it is not trusted by others.
set -eu
name="ClipNest Local Signing"
if security find-identity -p codesigning | grep -q "\"$name\""; then
  echo "\"$name\" already exists"; exit 0
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
CNF
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$tmp/key.pem" -out "$tmp/cert.pem" -days 3650 -config "$tmp/cert.cnf" 2>/dev/null
pass=$(openssl rand -hex 12)
openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -name "$name" -out "$tmp/id.p12" \
  -passout "pass:$pass" -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1
security import "$tmp/id.p12" -k ~/Library/Keychains/login.keychain-db -P "$pass" -T /usr/bin/codesign -f pkcs12
echo "Created \"$name\". Run ./build.sh, then grant Accessibility once more."
