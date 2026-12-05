#!/usr/bin/env bash
set -euo pipefail
umask 077
source "$HOME/pki-lab/lab.env"

if [[ $# != 3 ]]; then
    printf 'Usage: bash issue.sh LABEL PROFILE SUBJECT\n' >&2
    exit 2
fi
label=$1 profile=$2 subject=$3
[[ $label =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || exit 2
log="$LAB/approvals/issuance.log"
refuse() {
    printf '%s REFUSED %s %s\n' "$(date -u +%FT%TZ)" "$label" "$1" >> "$log"
    printf 'Issuance refused: %s\n' "$1" >&2
    exit 1
}
case "$profile:$subject" in
    server:portal.dhrubotara.test|server:upload.dhrubotara.test|server:wrong-type.dhrubotara.test)
        purpose=$'extendedKeyUsage = serverAuth\nsubjectAltName = DNS:'"$subject" ;;
    branch:branch-01.dhrubotara.test|branch:branch-revoke.dhrubotara.test|branch:branch-demo.dhrubotara.test|branch:branch-expired.dhrubotara.test|branch:branch-unenrolled.dhrubotara.test)
        purpose='extendedKeyUsage = clientAuth' ;;
    pdf:pathologist.dhrubotara.test|pdf:signer-revoke.dhrubotara.test)
        # RFC 9336 id-kp-documentSigning. An absent EKU does not restrict TLS use.
        purpose=$'keyUsage = critical, digitalSignature, nonRepudiation\nextendedKeyUsage = 1.3.6.1.5.5.7.3.36' ;;
    *) refuse out-of-policy-profile-or-name ;;
esac

exec 9> "$LAB/approvals/issue.lock"
flock -n 9 || refuse operator-busy
csr="$LAB/xfer/$label.csr"
approval="$LAB/approvals/$label.txt"
[[ -f $csr && -s $approval ]] || refuse missing-CSR-or-approval
[[ ! -e "$LAB/xfer/$label.pem" ]] || refuse output-already-exists
read -r approved_profile approved_subject approved_hash ref extra < "$approval"
hash=$(sha256sum "$csr" | cut -d ' ' -f 1)
[[ $approved_profile == "$profile" && $approved_subject == "$subject" && $approved_hash == "$hash" && $ref =~ ^APR-[0-9]+$ && -z $extra ]] || refuse approval-does-not-match
[[ $(openssl req -in "$csr" -noout -subject -nameopt RFC2253) == "subject=CN=$subject" ]] || refuse CSR-subject-mismatch
openssl req -in "$csr" -noout -verify >/dev/null || refuse invalid-CSR-signature
pubinfo=$(openssl req -in "$csr" -noout -pubkey | openssl rsa -pubin -text -noout 2>/dev/null) || refuse not-RSA
[[ $pubinfo == 'Public-Key: (2048 bit)'$'\n'* ]] || refuse wrong-RSA-size

ext="$LAB/xfer/$label.ext"
{
    printf '[ leaf ]\nbasicConstraints = critical, CA:false\nsubjectKeyIdentifier = hash\nauthorityKeyIdentifier = keyid:always\n'
    printf 'crlDistributionPoints = URI:http://pki.dhrubotara.test:8081/issuing.crl\n'
    if [[ $profile != pdf ]]; then printf 'keyUsage = critical, digitalSignature\n'; fi
    printf '%s\n' "$purpose"
} > "$ext"
trap 'rm -f "$ext"' EXIT
validity=()
if [[ $profile:$subject == branch:branch-expired.dhrubotara.test ]]; then
    validity=(-startdate "$(date -u -d '2 days ago' +%y%m%d%H%M%SZ)" -enddate "$(date -u -d '1 day ago' +%y%m%d%H%M%SZ)")
fi
if ! podman exec -it track2-issuing openssl ca -batch -notext -config /pki/issuing.cnf \
    -extfile "/exchange/$label.ext" -extensions leaf "${validity[@]}" \
    -in "/exchange/$label.csr" -out "/exchange/$label.pem"; then
    refuse CA-command-failed-check-state-before-retrying
fi
serial=$(openssl x509 -in "$LAB/xfer/$label.pem" -noout -serial)
printf '%s ISSUED %s %s %s %s %s\n' "$(date -u +%FT%TZ)" "$ref" "$label" "$profile" "$subject" "$serial" >> "$log"
