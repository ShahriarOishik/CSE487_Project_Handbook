#!/usr/bin/env bash
# Source this file from the regular lab account, after loading lab.env.

init_issuer_state() (
    set -eu
    umask 077
    mkdir -m 700 "${LAB:?Load lab.env first}/issuer-state"
    mkdir "$LAB/issuer-state/newcerts"
    : > "$LAB/issuer-state/index.txt"
    printf 'unique_subject = no\n' > "$LAB/issuer-state/index.txt.attr"
    printf '1000\n' > "$LAB/issuer-state/serial"
    printf '1000\n' > "$LAB/issuer-state/crlnumber"
)

start_root_ceremony() (
    set -eu
    local mount=${1:?Supply the root volume mount path} device
    device=$(findmnt -n -o SOURCE --mountpoint "$mount") || {
        printf 'Root volume is not mounted at %s\n' "$mount" >&2
        exit 1
    }
    if [[ $(lsblk -dn -o TYPE -- "$device") != crypt || ! -w $mount/root-state ]]; then
        printf 'Expected the unlocked encrypted volume and writable root-state directory at %s\n' "$mount" >&2
        exit 1
    fi
    podman run --rm -it --name track2-root-ceremony --pull=never --network none --cap-drop=all \
        --security-opt=no-new-privileges --read-only \
        -v "$mount/root-state:/state:rw" -v "${LAB:?Load lab.env first}/xfer:/exchange:rw" \
        localhost/track2-ca:1 sh
)

make_leaf_csr() (
    umask 077
    set -C
    local label=$1 subject=$2 key csr
    shift 2
    [[ $label =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || return 2
    key="${LAB:?Load lab.env first}/keys/$label.key"
    csr="$LAB/xfer/$label.csr"
    if [[ -e $key || -e $csr ]]; then
        printf 'Existing key or CSR for %s; inspect before retrying.\n' "$label" >&2
        return 1
    fi
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 "$@" > "$key" || return
    openssl req -new -sha256 -key "$key" -subj "/CN=$subject" > "$csr"
)

approve_and_issue() {
    local label=$1 profile=$2 subject=$3 ref=$4 approved_hash
    [[ $label =~ ^[a-z0-9][a-z0-9-]{0,39}$ && $ref =~ ^APR-[0-9]+$ ]] || return 2
    read -r -p "Approved SHA-256 digest for $label: " approved_hash || return
    if [[ ! $approved_hash =~ ^[0-9a-f]{64}$ ]]; then
        printf 'Expected exactly 64 lowercase hex digits\n' >&2
        return 1
    fi
    (umask 077; printf '%s %s %s %s\n' "$profile" "$subject" "$approved_hash" "$ref" \
        > "${LAB:?Load lab.env first}/approvals/$label.txt") || return
    bash "${KIT:?Load lab.env first}/issue.sh" "$label" "$profile" "$subject"
}

check_certificate_key() (
    set -eu
    local kind=$1 source=$2 cert=$3 expected actual
    case $kind in
        csr) expected=$(openssl req -in "$source" -noout -pubkey) ;;
        key) expected=$(openssl pkey -in "$source" -pubout) ;;
        *) printf 'Usage: check_certificate_key csr|key SOURCE CERTIFICATE\n' >&2; exit 2 ;;
    esac
    actual=$(openssl x509 -in "$cert" -noout -pubkey)
    if [[ -z $expected || $expected != "$actual" ]]; then
        printf 'Public key mismatch: %s and %s\n' "$source" "$cert" >&2
        exit 1
    fi
    printf 'PASS: public key matches %s\n' "$cert"
)
