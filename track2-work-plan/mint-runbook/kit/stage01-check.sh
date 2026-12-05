#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
    server)
        [[ $# -eq 1 ]] || exit 2
        scratch=$(mktemp -d "$HOME/pki-lab/.stage01.XXXXXXXX")
        net="track2-stage01-$$"
        trap 'rm -rf -- "$scratch"' EXIT
        podman network create --internal "$net"
        trap 'podman network rm "$net"; rm -rf -- "$scratch"' EXIT
        podman run --rm --pull=never --network "$net" \
            --cap-drop=all --security-opt=no-new-privileges --read-only \
            -v "$scratch:/exchange:rw" localhost/track2-ca:1 sh -ec '
                routes=$(ip -4 route show default)
                test -z "$routes"
                routes=$(ip -6 route show default)
                test -z "$routes"
                printf "track2-stage01\n" > /exchange/check.txt
            '
        grep -Fxq track2-stage01 "$scratch/check.txt"
        printf 'PASS: rootless internal network and writable mount\n'
        ;;
    root)
        [[ $# -eq 2 && $2 == /* && $2 != / ]] || exit 2
        mount=$2
        if ! findmnt --mountpoint "$mount" >/dev/null; then
            printf 'Root volume is not mounted at %s\n' "$mount" >&2
            exit 1
        fi
        # Check that the exact mount is backed by a decrypted block volume.
        source_device=$(findmnt -n -o SOURCE --mountpoint "$mount")
        if [[ $(lsblk -dn -o TYPE -- "$source_device") != crypt ]]; then
            printf 'Expected a decrypted block volume at %s\n' "$mount" >&2
            exit 1
        fi
        sudo install -d -m 700 -o "$(id -un)" -g "$(id -gn)" "$mount/root-state"
        podman run --rm --pull=never --network none \
            --cap-drop=all --security-opt=no-new-privileges --read-only \
            -v "$mount/root-state:/state:rw" localhost/track2-ca:1 sh -ec '
                marker=$(mktemp /state/.stage01-check.XXXXXXXX)
                rm -- "$marker"
            '
        printf 'PASS: offline root container can write to the mounted root volume\n'
        ;;
    *)
        printf 'Usage: bash stage01-check.sh server | root /absolute/path/to/root-mount\n' >&2
        exit 2
        ;;
esac
