# Dhrubotara lab certificate policy (R4 template)

<!-- Fill in bracketed items and export the final policy in three pages or fewer. See ca-policy-check.md for the separate review instructions. -->

**Version and date:** [ ] · **Policy owner:** [ ] · **Independent reviewer:** [ ] · **Testing authorization and root arrangement approval:** [ ]

## 1. Scope and trust

This private PKI supports the lab portal, branch uploads, and synthetic PDF reports. Only approved `.test` identities may be issued. The [agreed root environment] is disconnected and its encrypted key volume detached between ceremonies. The issuing CA runs in a rootless container on the Server VM; its host administrator remains trusted. Install the root certificate only in lab verifiers after comparing its SHA-256 fingerprint through an independent channel. TLS endpoints serve the leaf and intermediate; the intermediate is not a trust anchor.

## 2. Certificate profiles and approvals

All profiles below use RSA keys and RSA with SHA-256 **for certificate signatures**. Key usage (KU) constrains key operations, and extended key usage (EKU) constrains the certificate's purpose. `CA:FALSE` applies to all leaves.

| Profile | Approved identity and use | Key size / validity | Approval → signing operator |
|---|---|---|---|
| Offline root | CN `Root-CA.dhrubotara.test`; `CA:TRUE, pathlen:1`; KU `keyCertSign`, `cRLSign`. Self-signs, signs the issuing CA and signs root CRLs. | 3072 bits / 1,825 days | [PKI owner] and [independent reviewer] approve the ceremony → [offline root custodian] |
| Online issuer | CN `Issuing-CA.dhrubotara.test`; `CA:TRUE, pathlen:0`; KU `keyCertSign`, `cRLSign`. Signs leaves and issuing CRLs; may not create further CA tiers. | 3072 bits / 365 days | [PKI owner] and [independent reviewer] approve the CSR subject, key and digest → [offline root custodian] |
| TLS server | `portal.dhrubotara.test` and `upload.dhrubotara.test`, each with its own key, matching CN and exact DNS SAN. KU `digitalSignature`; EKU `serverAuth` only. | 2048 bits / 90 days | [Service owner] confirms endpoint and request; [independent reviewer] approves profile and digest → [issuer operator] |
| Branch client | CN `branch-01.dhrubotara.test` for the primary device; one key per device. KU `digitalSignature`; EKU `clientAuth` only. Record issuer, serial and stable device ID in the enrollment register; the single-issuer lab's Nginx map uses the serial. | 2048 bits / 90 days | [Branch owner] confirms device; [independent reviewer] approves profile and digest → [issuer operator] |
| PDF signer | Organization signer CN `pathologist.dhrubotara.test`. KU `digitalSignature`, `nonRepudiation`; document-signing EKU only (RFC 9336, `1.3.6.1.5.5.7.3.36`). Approve each report separately from certificate issuance. | 2048 bits / 90 days | [Signing workflow owner] confirms identity and use; [independent reviewer] approves profile and digest → [issuer operator] |

**Why these choices:** The offline root limits routine key exposure; `pathlen:0` limits the online issuer's authority. RSA and SHA-256 interoperate with the lab's OpenSSL, TLS and PDF tools, with larger keys for the longer-lived CA tiers. The five-year root reduces trust reinstallation; the one-year issuer and 90-day leaves limit credential lifetime while retaining a manageable renewal workload. Exact DNS SANs and distinct purposes reduce credential misuse. One organization signer simplifies operation for the two IT officers; the trade-off is a wider impact if that key is compromised. [Add your team's rationale and A4/A5 references.]

## 3. Issuance, renewal and revocation

- Verify the requester, approved identity, CSR signature, public-key size, and reviewer-recorded SHA-256 digest before signing. Record requester, owner, issuer, profile, reviewer, digest, approval ID, serial, issue/expiry dates and status. The CA sets the extensions; it does not copy them from a CSR. The issuance wrapper checks and logs missing approval and profile violations. The issuer operator's ability to invoke OpenSSL directly is a trust boundary; independent review is a team procedure. Renew with a new key and approval; check manually before issuing that the new certificate will expire no later than its issuer.
- **Test exceptions:** restrict `wrong-type`, `branch-expired`, `branch-unenrolled`, `branch-revoke`, `branch-demo`, and `signer-revoke` to the approved tests and record each identity and approval. The expired branch certificate is deliberately backdated. The separate untrusted test CA is never trusted by lab services. [Record any approved extension-specific profiles separately.]
- **Status:** [revocation approver and fallback] authorize revocations. The issuer cert points to `http://pki.dhrubotara.test:8081/root.crl` (30-day CRL); leaves point to `http://pki.dhrubotara.test:8081/issuing.crl` (four-hour CRL). [Status operator] checks CRLs at the start of sessions, refreshes the root CRL by day 20, and publishes promptly after each revocation. Target rejection of a revoked branch cert on a new connection within five minutes of approval during staffed lab operation. Nginx rejects revoked clients or stale local status. Branch clients may use previously verified CRLs until `nextUpdate`, then stop; this preserves availability briefly but may miss a new revocation during the cache window. The PDF verifier requires current fetched status; Firefox's HTTPS demo does not prove private-CRL enforcement. [Reference Stage 05 procedures and evidence.]

## 4. Key custody and review

The root and issuing keys are passphrase-protected; the root also uses encrypted detachable storage. The TLS keys are root-owned with mode `0600` when deployed; branch keys stay at the device, and the organization signer uses a separate encrypted key on the Server. [Name the custodians and reference the R9 inventory for backup or reissue, rotation, and compromise actions.] Any CA backup stays offline and encrypted with its matching state and counters. In a compromise, suspend use, revoke or replace trust as appropriate, reissue and notify affected parties. Keep private keys, passphrases and secret-bearing backups out of shared evidence.

**Review evidence:** [record TC-01 for the valid chain, TC-04 for approval refusal, TC-05 for the branch-as-server TLS rejection, and the evidence ID for the detached root].
