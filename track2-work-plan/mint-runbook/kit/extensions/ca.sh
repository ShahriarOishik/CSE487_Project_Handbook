#!/usr/bin/env bash
set -euo pipefail
umask 077
source "$HOME/pki-lab/lab.env"
config="$KIT/extensions/ext-issuer.cnf"
# This file has a SAN value even when a non-server extension is selected.
export EXT_NAME=unused.dhrubotara.test
action=${1:?Specify init, intermediate, sign-ca, or issue}
export EXT_STATE=${2:?Specify the dedicated extension CA directory}
case $action in
    init)
        name=${3:?Specify a test CA name}
        [[ $name =~ ^[a-zA-Z0-9-]+\.dhrubotara\.test$ ]]
        mkdir -m 700 "$EXT_STATE"
        mkdir "$EXT_STATE/newcerts"
        : > "$EXT_STATE/index.txt"
        printf '1000\n' > "$EXT_STATE/serial"
        openssl req -new -newkey rsa:3072 -x509 -days 90 -sha256 \
            -subj "/CN=$name" -addext 'basicConstraints=critical,CA:true,pathlen:1' \
            -addext 'keyUsage=critical,keyCertSign,cRLSign' -addext 'subjectKeyIdentifier=hash' \
            -keyout "$EXT_STATE/ca.key" -out "$EXT_STATE/ca.pem"
        ;;
    sign-ca)
        csr=${3:?Specify a reviewed intermediate CSR}
        out=${4:?Specify a new public output}
        [[ ! -e $out ]]
        openssl ca -config "$config" -extensions intermediate -days 30 -notext -in "$csr" -out "$out"
        ;;
    intermediate)
        name=${3:?Specify a test CA name}
        root=${4:?Specify the dedicated signing root directory}
        [[ $name =~ ^[a-zA-Z0-9-]+\.dhrubotara\.test$ ]]
        mkdir -m 700 "$EXT_STATE"
        mkdir "$EXT_STATE/newcerts"
        : > "$EXT_STATE/index.txt"
        printf '1000\n' > "$EXT_STATE/serial"
        openssl req -new -newkey rsa:3072 -sha256 -subj "/CN=$name" \
            -keyout "$EXT_STATE/ca.key" -out "$EXT_STATE/request.pem"
        out="$EXT_STATE/ca.pem"
        csr="$EXT_STATE/request.pem"
        EXT_STATE="$root" openssl ca -config "$config" -extensions intermediate -days 30 -notext -in "$csr" -out "$out"
        ;;
    issue)
        label=${3:?Specify a leaf label}
        export EXT_NAME=${4:?Specify a lab .test hostname}
        profile=${5:-server}
        [[ $label =~ ^[a-z0-9-]+$ && $EXT_NAME =~ ^[a-z0-9-]+\.dhrubotara\.test$ ]]
        [[ $profile == server || $profile == ocsp_server || $profile == responder ]]
        mkdir -p "$EXT_STATE/leaves"
        out="$EXT_STATE/leaves/$label"
        mkdir -m 700 "$out"
        openssl req -new -newkey rsa:2048 -noenc -sha256 -subj "/CN=$EXT_NAME" \
            -keyout "$out/key.pem" -out "$out/request.pem"
        openssl ca -config "$config" -extensions "$profile" -notext -in "$out/request.pem" -out "$out/cert.pem"
        ;;
    *) printf 'Unknown extension CA action: %s\n' "$action" >&2; exit 2 ;;
esac
