#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"
umask 077
set -C

key="$LAB/keys/untrusted-ca.key"
cert="$LAB/public/untrusted-ca.pem"
if [[ -e $key || -e $cert ]]; then
    printf 'Untrusted test key or certificate already exists; inspect before retrying.\n' >&2
    exit 1
fi

# Use guarded redirections so a repeat cannot overwrite existing keys.
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 > "$key"
openssl req -new -x509 -key "$key" -days 7 -sha256 \
    -subj /CN=Untrusted-Test-CA.dhrubotara.test -addext 'basicConstraints=critical,CA:true' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' > "$cert"
