# Complete and verify the R4 certificate policy

Use this checklist outside the **three-page policy**. The Track 2 specification (§4.1, R4) requires the policy *and* evidence that the two-tier CA works. The [policy template](ca-policy-template.md) describes the decisions; [Stage 02](02-ca.md) builds the CA and runs the tests. The checks below only read public certificates.

## 1. Before generating keys

1. Copy the policy template to your team's working directory and replace its placeholders with the actual owner, approvers, operators, and authorization references. Resolve any change to the template profiles before signing; review the matching configurations in `kit/root.cnf`, `kit/issuing.cnf` and `kit/issue.sh` if your choices differ from the runbook.
2. Have the reviewer check that each of the **server, branch client and document-signing** profiles has an algorithm, key size, lifetime, allowed uses and named approver. Keep the root and issuer profiles, explain the choices, and record who handles exceptions, renewal and revocation. Review the separate [key inventory and incident procedures](05-lifecycle.md#s6--record-key-management-and-test-access-r9--tc-20).
3. Save the agreed version with its date and approval reference before [Server S1](02-ca.md#s1--initialize-the-issuing-ca-state-and-start-its-container). Use the policy when reviewing every CSR. Keep version history if results require a change; record what was actually issued rather than silently revising a decision after the test.

## 2. On the Server — compare the issued certificates to the policy

Load the Stage 01 settings. Run these checks after Stage 02 has finished issuance. No CA key or root disk is needed to inspect the certificates.

```bash
source "$HOME/pki-lab/lab.env"
```

Confirm the root has a 3072-bit RSA public key, `CA:TRUE, pathlen:1`, CA key usages, and the planned 1,825-day lifetime. Record its public SHA-256 fingerprint and compare it to the independent ceremony record. Verify the issuing chain against this root only.

```bash
openssl x509 -in "$LAB/public/root.pem" -noout -text -fingerprint -sha256
```

```bash
openssl verify -x509_strict -check_ss_sig -no-CApath -no-CAstore -CAfile "$LAB/public/root.pem" "$LAB/public/issuing.pem"
```

Confirm the issuer has a 3072-bit RSA public key, `CA:TRUE, pathlen:0`, CA key usages, a 365-day lifetime, and the root CRL URL. Review the public signature algorithm and dates along with the root/issuer names.

```bash
openssl x509 -in "$LAB/public/issuing.pem" -noout -text
```

For the leaves, inspect the two exact DNS names, `CA:FALSE`, KU/EKU, validity, key size, signature algorithm, and issuing CRL URL. Review the Server's copy of the primary branch certificate; if reviewing after renewal, use `branch-01-v2.pem` for the active branch profile. Compare each certificate serial to its corresponding approval or issuance entry. Keep relevant public metadata and sanitized log rows in A7/evidence.

```bash
openssl x509 -in "$LAB/public/portal.pem" -noout -text
```

```bash
openssl x509 -in "$LAB/public/upload.pem" -noout -text
```

```bash
openssl x509 -in "$LAB/xfer/branch-01.pem" -noout -text
```

```bash
openssl x509 -in "$LAB/public/signer.pem" -noout -text
```

```bash
tail -n 12 "$LAB/approvals/issuance.log"
```

## 3. On the Client — verify the required behaviors

1. Use [Stage 03 C3](03-https.md#c3--verify-certificate-chains-hostname-rejection-and-browser-trust) for TC-01 and confirm both lab services present the expected leaf and intermediate.
2. Use [Stage 02 Client C6](02-ca.md#c6--verify-the-returned-branch-certificate) for TC-05. A valid branch certificate must pass `sslclient` verification and then be refused in the loopback TLS server test with **`unsuitable certificate purpose`**. Preserve that evidence from before rotation; if rerunning after rotation, use the active branch certificate and key for a clean case. A refusal caused by revocation or failed trust is not a purpose-test pass.
3. Attach the offline root evidence from [Stage 02 C4](02-ca.md#c4--export-public-files-and-take-the-root-offline). Pair the Client results with the Server's [TC-04 issuance refusal](02-ca.md#s5--review-test-refusal-and-issue-the-four-leaves) and the approval records. Record the actual results and evidence IDs in the policy review and A7.

## 4. Final review

Export the filled policy and open the **exported** version in a PDF viewer to confirm it is at most **three pages**. Put command transcripts, full certificate output, and logs in the evidence appendices. Have the reviewer verify that all placeholders are filled and that any deviations from the template are explained and supported by the observed lab configuration. The separate Mini Project Brief and Rubric takes precedence if it states a different submission procedure.
