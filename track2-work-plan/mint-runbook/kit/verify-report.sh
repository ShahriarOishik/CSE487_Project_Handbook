#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"
if [[ $# -gt 2 || ( $# -eq 2 && $2 != --fixture ) ]]; then
    printf 'Usage: bash verify-report.sh [FILE [--fixture]]\n' >&2
    exit 2
fi
gui=0
if [[ $# == 0 ]]; then
    gui=1
    file=$(zenity --file-selection --title='Select the original signed PDF' --file-filter='PDF files | *.pdf') || exit 1
else
    file=$1
fi
opts=()
if [[ ${2:-} == --fixture ]]; then opts=(--fixture); fi
cache="$LAB/pdf-status"
if ! bash "$KIT/refresh-status.sh" --require-live "$cache"; then
    result='NOT VERIFIED — current status unavailable. Contact the lab; do not rely on this copy.'
    code=1
elif result=$("$LAB/pdf-venv/bin/python" "$KIT/pdf-tool.py" verify "$file" \
    "$LAB/public/root.pem" "$cache/issuing.pem" "$cache/root.pem" "${opts[@]}"); then
    code=0
else
    code=1
fi
printf '%s\n' "$result"
if (( gui )); then
    if (( code )); then
        zenity --warning --title='Report verification' --no-markup --text="$result" || true
    else
        zenity --info --title='Report verification' --no-markup --text="$result" || true
    fi
fi
exit "$code"
