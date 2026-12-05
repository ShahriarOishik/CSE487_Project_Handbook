# 03 — Certificate authorities and profiles

**Requirements:** R4 (two-tier CA and certificate policy), R9 (key management); prerequisites for R5–R8.  
**Prerequisites:** An approved proposal and the isolated environment from [stage 2](02-isolated-vm-network.md).  
**Result:** A public root and issuing chain that the lab can validate, with separate certificate profiles for each service.

## 1. Finish the certificate policy before issuing anything

- [ ] Keep the policy to **three pages or fewer**. Record approved algorithms and key sizes, validity periods, allowed names and uses, who approves issuance, and who owns each private key. Justify choices using the standards comparison in A5.
- [ ] Define the five profiles below. For leaves, specify certificate identity, key usage, any extended key usage (EKU), expiry, and applicable status publication addresses. Check what the selected verifiers actually enforce.

| Profile | Decide and document |
|---|---|
| Offline root CA | Permitted CA use; ability to sign the intermediate and root-issued CRLs if used; protection and access to its offline key |
| Online issuing CA | Authority to issue leaves, CA constraints preventing further intermediates, CA key usage, and its own revocation status plan |
| TLS server | Exact `.test` DNS names in Subject Alternative Name (SAN), server authentication purpose, and key ownership per service |
| Branch client | Stable device identity, client authentication purpose, mapping to an approved branch/device, and one key per device |
| Document signer | Pathologist or organization identity; signing purpose and key usage supported by the PDF verifier; no TLS client/server authentication purpose |

## 2. Build the root, then the issuing CA

- [ ] Generate the root key and certificate in the network-disabled root environment. Record the public fingerprint and policy details. Keep its certificate operation records with the offline state.
- [ ] Generate the issuing CA key and certificate signing request (CSR) in the issuing container. Transfer only the CSR to the offline environment, review it, and have the offline root sign it with the agreed intermediate profile.
- [ ] Transfer back only public outputs: root and issuing certificates and the root-issued CRL if required by the selected chain-validation policy. Verify the public root fingerprint through an agreed trusted channel.
- [ ] Shut down the offline root environment and detach its storage. Do not copy the root private key to the issuing container or the online server storage.
- [ ] Set up the issuing CA’s restricted key and issuance-state storage. Maintain an issuance record with serial, profile, owner, approval reference, issue/expiry dates, and status. Make the approval path testable: an out-of-policy or unapproved request must be refused or alerted under the chosen rules.

## 3. Issue and verify an initial batch

- [ ] Generate leaf keys where they will be used: TLS server keys on the Server VM, the branch key on the Client VM, and a separate signer key in its designated signing environment. Transfer CSRs rather than private keys.
- [ ] Verify names, owners, and approvals before issuing the portal, upload, authorized branch, and signer certificates. Use distinct labels for working certs and disposable test certs; avoid changing the global clock to create expired fixtures.
- [ ] Install only the public root certificate as a trust anchor in the appropriate lab guest/verifier stores. Keep the issuing CA certificate available for building the chain, not as an independent trust anchor.
- [ ] Inspect serials, validity, constraints, SANs, usage extensions, and public fingerprints. Check that the intended root-to-leaf chain validates and confirm that verifier purpose checking rejects a branch certificate for TLS server authentication.
- [ ] Record what belongs in the deployed chain: leaf plus required intermediate(s); the root is already trusted by the lab client and normally is not served by the HTTPS endpoint.

## 4. Complete the key inventory and evidence

- [ ] For each key type, document creation, storage location/permissions, backup or reissue policy, rotation, and compromise actions. Distinguish leaf compromise from issuing or root CA compromise; cover revoke, reissue or replace trust as applicable, and notify.
- [ ] Record the offline-root shutdown, public chain, per-profile certificate metadata, and the approval/purpose checks using evidence IDs. Export no keys, passphrases, or secret-bearing snapshots.

**Exit gate:** The real lab certificates chain to the expected root; profile purpose and approval checks have evidence; the root is offline. Continue with [04 — HTTPS](04-https-services.md). The [PDF stage](07-pdf-signing.md) can start in parallel after the signer profile is available.
