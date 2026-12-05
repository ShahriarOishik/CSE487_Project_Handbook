# 06 — Create, sign, and verify synthetic PDF reports

**Requirement:** R8. Use the Server to create and sign reports, and the Client to verify them. Stage 02 supplies the keys and certificates; Stage 03 serves both CRLs. Run the revocation and status-outage checks when Stage 05 has restored normal status. Run one command block at a time and check its result.

If you copied the kit earlier, update `pdf-tool.py` in `~/pki-lab/kit/` on both VMs before starting. The current verifier requires the signature to cover the entire final PDF.

| Order | Where to work | What moves between VMs |
|---|---|---|
| 1 | [Server S1–S3](#1-server-setup) | Send `original-signed.pdf`, `edited-signed.pdf`, and `signer-drill.pdf` to the Client. |
| 2 | [Client C1–C2](#2-client-setup) | Confirm the original verifies, the edit fails, and the drill PDF verifies in fixture mode. |
| 3 | [Server S4](#s4--revoke-only-the-test-signer) → [Client C3](#c3--verify-the-revoked-signer-tc-19) | Revoke the drill signer and publish the new CRL; recheck the same PDF bytes on the Client. |
| 4 | [Server S5](#s5--control-the-status-only-pdf-drill) and [Client C4](#c4--test-unavailable-status-and-recovery-tc-27), then Client C5 | Test status failure and recovery, then let a teammate try the desktop guide. |

**Signing policy:** This lab uses one organization signer. A fictional pathologist approves each report and a designated operator signs it. Record who approved the report and who used the key. One signer is simpler for the small IT team, but a compromise affects every report issued under that credential. Document the choice in the report. The verifier checks **current** trust and revocation status. This lab has no trusted timestamp; it cannot establish that a report was signed before a revocation or expiry. Explain how a trusted timestamp and archived validation data could support historical validation. Address legal recognition separately in the report.

## 1. Server setup

### S1 — Check the signing tools, profile, and status

1. On the **Server VM**, load the lab settings and the CA helper. Set `PY` to the interpreter installed in Stage 01. Repeat these setup commands in a new Server terminal.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

   ```bash
   PY="$LAB/pdf-venv/bin/python"
   ```

2. Check the Python dependencies and confirm the tool starts. Expect `No broken requirements found` and help listing `report`, `sign`, `edit`, and `verify`. Record the version of `pyHanko` and `reportlab` in A8.

   ```bash
   "$PY" -m pip check
   ```

   ```bash
   "$PY" "$KIT/pdf-tool.py" --help
   ```

   ```bash
   "$PY" -m pip show pyHanko reportlab
   ```

3. Inspect the current signer certificate. Expect `pathologist.dhrubotara.test`, current dates, `Digital Signature` and `Non Repudiation` key usage, and the RFC 9336 document-signing EKU (`1.3.6.1.5.5.7.3.36`). If the EKU is missing, use the corrected Stage 02 signer profile and certificate before continuing.

   ```bash
   openssl x509 -in "$LAB/public/signer.pem" -noout -subject -issuer -serial -dates -ext keyUsage,extendedKeyUsage
   ```

4. Confirm the certificate chain verifies and the encrypted signer key matches. Expect `OK` and `PASS`. Enter the signer passphrase at the key check; the command compares only the public keys.

   ```bash
   openssl verify -CAfile "$LAB/public/root.pem" -untrusted "$LAB/public/issuing.pem" "$LAB/public/signer.pem"
   ```

   ```bash
   check_certificate_key key "$LAB/keys/signer.key" "$LAB/public/signer.pem"
   ```

5. Fetch the current CRLs from the publication URLs. Running the status helper from the Server uses the same lab hostnames as the Client. Then check the signing certificate and issuing CA against those signed CRLs. Expect `signer.pem: OK` before signing. If status is stale, follow [Stage 05 S1](05-lifecycle.md#s1--check-revocation-evidence-and-keep-the-crls-current) to refresh it; if you are returning from the outage drill, confirm its status flag was removed. If the active signer is revoked, stop and follow the key-management procedure rather than signing another report.

   ```bash
   bash "$KIT/refresh-status.sh" --require-live "$LAB/pdf-preflight-status"
   ```

   ```bash
   openssl verify -crl_check_all -CRLfile "$LAB/pdf-preflight-status/crls.pem" -CAfile "$LAB/public/root.pem" -untrusted "$LAB/public/issuing.pem" "$LAB/public/signer.pem"
   ```

### S2 — Create, approve, and sign the original report

1. Create a private work directory and generate the unsigned synthetic report. The file contains invented data and the reference `LAB-PDF-001`.

   ```bash
   install -d -m 700 "$LAB/reports"
   ```

   ```bash
   "$PY" "$KIT/pdf-tool.py" report "$LAB/reports/unsigned.pdf"
   ```

2. Hash the unsigned source. Have the fictional pathologist review the report and record the reference, hash, approval and UTC time in the build log. Sign only that approved source.

   ```bash
   sha256sum "$LAB/reports/unsigned.pdf"
   ```

3. Sign using the encrypted organization key and public certificate. Enter the passphrase at the prompt. The tool produces `original-signed.pdf` and embeds the issuing certificate to help the recipient build the chain. If a failed run left a partial output, inspect it and move it aside before retrying; the tool refuses to overwrite an existing file.

   ```bash
   "$PY" "$KIT/pdf-tool.py" sign "$LAB/reports/unsigned.pdf" "$LAB/xfer/original-signed.pdf" "$LAB/keys/signer.key" "$LAB/public/signer.pem" "$LAB/public/issuing.pem"
   ```

4. Create the controlled edited copy for TC-12. The tool changes the synthetic result from `NORMAL` to `URGENT` without changing the signature bytes, so the signature integrity check can detect the changed content. The genuine original remains intact.

   ```bash
   "$PY" "$KIT/pdf-tool.py" edit "$LAB/xfer/original-signed.pdf" "$LAB/xfer/edited-signed.pdf"
   ```

### S3 — Create a separate signer for the revocation drill

1. Generate an encrypted key and request for the disposable signer. The helper will stop if those files already exist. Inspect the CSR, record its digest, and have the reviewer approve it specifically as a PDF test signer. Make sure the issuing CA can cover the planned 90-day validity. Keep the test key on the Server.

   ```bash
   make_leaf_csr signer-revoke signer-revoke.dhrubotara.test -aes-256-cbc
   ```

   ```bash
   openssl req -in "$LAB/xfer/signer-revoke.csr" -noout -verify -subject -text
   ```

   ```bash
   sha256sum "$LAB/xfer/signer-revoke.csr"
   ```

   ```bash
   openssl x509 -in "$LAB/public/issuing.pem" -noout -enddate
   ```

2. Check that the issuing container is running. Start it only if stopped. Use your actual approval reference instead of `APR-031`, then enter the reviewer-recorded digest and the issuing-key passphrase when asked. Expect `signer-revoke.pem` in `xfer/`.

   ```bash
   podman ps --filter name=track2-issuing
   ```

   ```bash
   podman start track2-issuing
   ```

   ```bash
   approve_and_issue signer-revoke pdf signer-revoke.dhrubotara.test APR-031
   ```

3. Check the returned certificate against the test key, then sign the approved synthetic source with that key. The output `signer-drill.pdf` will be verified twice, before and after revocation, without modifying or re-signing it.

   ```bash
   check_certificate_key key "$LAB/keys/signer-revoke.key" "$LAB/xfer/signer-revoke.pem"
   ```

   ```bash
   "$PY" "$KIT/pdf-tool.py" sign "$LAB/reports/unsigned.pdf" "$LAB/xfer/signer-drill.pdf" "$LAB/keys/signer-revoke.key" "$LAB/xfer/signer-revoke.pem" "$LAB/public/issuing.pem"
   ```

4. Record the three hashes. **Transfer Server → Client:** copy only the three PDFs from Server `xfer/` to Client `xfer/` using the Stage 01 exchange, then disconnect it. The Client uses its existing lab root and fetched CRLs; the signer key and certificate request stay on the Server. Wait for C2 to confirm the pre-revocation result before proceeding to S4.

   ```bash
   sha256sum "$LAB/xfer/"{original-signed,edited-signed,signer-drill}.pdf
   ```

### S4 — Revoke only the test signer

1. After Client C2 records a passing fixture verification, obtain approval to revoke the test signer. Read the serial and confirm the subject is `signer-revoke.dhrubotara.test`. Record the approval, serial, time and reason. Leave the main signer valid.

   ```bash
   openssl x509 -in "$LAB/xfer/signer-revoke.pem" -noout -subject -serial
   ```

   ```bash
   date -u
   ```

2. Revoke the disposable certificate, then generate a higher-numbered issuing CRL. The issuing CA prompts for its own passphrase. The root stays offline; its existing CRL must still be current.

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -revoke /exchange/signer-revoke.pem -crl_reason cessationOfOperation
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

3. Publish the fresh CRL using the existing publisher. Check the printed CRL information. If publishing fails, restore normal service before asking the Client to verify. No file transfer is needed: the Client reuses the same PDF and obtains the updated status over the lab network.

   ```bash
   bash "$KIT/publish-crls.sh"
   ```

### S5 — Control the status-only PDF drill

1. After C3 passes, agree on a short test window. Keep the lab network and Server HTTPS running. At C4's request, create the existing Stage 05 outage flag, which makes the status host return `503`. There is no need to generate a short-lived CRL for this drill.

   ```bash
   sudo touch /var/lib/track2-status-offline
   ```

2. Once the Client records `NOT VERIFIED`, remove the flag promptly and confirm it can fetch status again. Reopening the status host here is sufficient if both CRLs remain current. Refresh stale CRLs using Stage 05 before claiming recovery.

   ```bash
   sudo rm -f /var/lib/track2-status-offline
   ```

## 2. Client setup

### C1 — Prepare the lab trust and verification tools

1. On the **Client VM**, load the lab settings. Check the local root SHA-256 fingerprint against the independently recorded fingerprint from Stage 02. The verifier reads this file directly and does not require a system-wide CA import. Stop if the fingerprint differs.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   openssl x509 -in "$LAB/public/root.pem" -noout -fingerprint -sha256
   ```

2. Confirm the PDF tool and Zenity are installed. The terminal verification checks can run without a GUI; C5 needs Zenity in the Xfce desktop session. Stage 01 provides both dependencies.

   ```bash
   "$LAB/pdf-venv/bin/python" "$KIT/pdf-tool.py" --help
   ```

   ```bash
   zenity --version
   ```

3. Check the hashes of all three received PDFs against the Server's values. A mismatch means the transfer is not a valid baseline for the test. Open the original and edited copies in Mint's PDF viewer to compare `NORMAL` and `URGENT`. Rendering the page does not verify the signature.

   ```bash
   sha256sum "$LAB/xfer/"{original-signed,edited-signed,signer-drill}.pdf
   ```

### C2 — Verify the original, edited copy, and pre-revocation fixture

1. Run TC-11 on the original. Expect `VERIFIED` and `pathologist.dhrubotara.test`. The verifier obtains both CRLs, checks the signature and its integrity, and checks the signer name, profile, chain, and current status.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

2. Run TC-12 on the edited copy. Expect `CHANGED OR INVALID` and a nonzero exit. A status-fetch error would be a different rejection; restore current status if needed before testing the edit.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/edited-signed.pdf"
   ```

3. Verify `signer-drill.pdf` in normal mode. Expect `NOT VERIFIED`, since it was signed by `signer-revoke.dhrubotara.test`, not the expected organization signer. Then run the second command with `--fixture`. Expect `VERIFIED`, since the deliberate test selector expects the fixture identity and its certificate has not yet been revoked. Save the output, file hash, and current issuing CRL number as the TC-19 baseline. Tell the Server to proceed to S4.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/signer-drill.pdf"
   ```

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/signer-drill.pdf" --fixture
   ```

   ```bash
   sha256sum "$LAB/xfer/signer-drill.pdf"
   ```

   ```bash
   openssl crl -in "$LAB/pdf-status/issuing.pem" -noout -crlnumber -lastupdate -nextupdate
   ```

### C3 — Verify the revoked signer (TC-19)

1. After the Server publishes revocation, verify the **same** drill PDF in fixture mode again. Expect `SIGNER OR CERTIFICATE CHAIN REVOKED`, with a nonzero exit. Compare the hash to the baseline and inspect the updated cached issuing CRL number. No edit or re-sign of the PDF is needed; the changed outcome comes from current signer status.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/signer-drill.pdf" --fixture
   ```

   ```bash
   sha256sum "$LAB/xfer/signer-drill.pdf"
   ```

   ```bash
   openssl crl -in "$LAB/pdf-status/issuing.pem" -noout -crlnumber -lastupdate -nextupdate
   ```

2. Verify the genuine report as a positive control. Expect it still to pass, which confirms the refusal was specific to the revoked signer. Save both outputs and the recorded certificate and CRL numbers.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

### C4 — Test unavailable status and recovery (TC-27)

1. After C3's genuine report passes, ask the Server to set the S5 status flag. Check that the issuing CRL URL returns `503`. Verify the genuine report again. Expect `NOT VERIFIED — current status unavailable`, even though a previous check warmed the cache. The PDF policy requires a live status fetch for each check.

   ```bash
   curl --noproxy '*' --max-time 5 -i "$STATUS/issuing.crl"
   ```

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

2. Ask the Server to clear the flag. Recheck the unchanged original; expect `VERIFIED` again. Save the before, outage and recovery results for the status policy in Stage 05.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

### C5 — Set up the doctor launcher and usability test (TC-23)

1. On the Client's Xfce desktop, first run the verifier with **no file argument**. Choose the genuine PDF in the picker and expect a result dialog. This is the mode the desktop launcher will use. Close the dialog before launching another check.

   ```bash
   bash "$KIT/verify-report.sh"
   ```

2. Print the launcher command with your actual kit path. Copy the resulting line without the terminal prompt. On the Xfce desktop, right-click an empty area and select **Create Launcher**. Set **Name** to `Verify Dhrubotara Report` and paste the printed line into **Command**. Leave **Run in terminal** unchecked and save. If Xfce asks to trust or mark the launcher executable, do so only for the launcher you just created.

   ```bash
   printf '/usr/bin/bash "%s/verify-report.sh"\n' "$KIT"
   ```

3. Give a non-technical teammate the [one-page doctor guide](doctor-verification-guide.md). Ask them to use the launcher unaided on the genuine and edited PDFs. Record their verdicts, how long it took, and any point where wording or setup confused them. Record the tool version, root fingerprint and CRL number with TC-23 evidence. After the drill, finish [Stage 05 C6](05-lifecycle.md#c6--rehearse-full-branch-link-loss-and-the-emergency-report-route-tc-22) using the genuine original.

## 3. Save the Stage 06 checkpoint

- [ ] Record the team’s signer model, report approval and timestamping decision. Keep both signer keys on the Server.
- [ ] Save TC-11, TC-12 and TC-19 evidence: genuine accepted, edited rejected, same test PDF accepted before and rejected after signer revocation.
- [ ] Save the TC-27 status-unavailable and recovery results. Confirm status publication is back online.
- [ ] Save the doctor guide and the observed Client usability results for TC-23, and finish the TC-22 alternate report delivery rehearsal.
- [ ] For the §11.2 recorded demo, show TC-11 passing and TC-12 failing on the Client. Keep the before/after signer revocation and usability evidence in the full test records.

**Gate:** After the checkpoint passes on the Mint lab, continue to [Stage 07 — Test, document and submit](07-deliver.md).
