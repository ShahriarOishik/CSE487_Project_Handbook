# 07 — Run the final tests, record the demo, and submit

**Requirements:** R10–R18 and final evidence for R1–R9; specification §§7–14. Use the two Mint VMs from Stages 01–06 and test only the isolated lab. Start the written work before the final run; this stage brings the implementation, evidence, and submission together. Get the Mini Project Brief and Rubric for the official forms, deadlines, and submission channels.

| Order | Where to work | Result |
|---|---|---|
| 1 | [Server S1](#1-server-setup-and-evidence), then [Client C1](#2-client-setup-and-verification) | Confirm a healthy baseline and agree on the run ID. |
| 2 | Server S2 and Client C2 together | Capture a count before and after each upload test, with the matching Client result and Server reason. |
| 3 | Client C3, Server S3–S4 and Client C4 | Finish PDF/lifecycle coverage and rehearse or record revocation and the AI approval test. |
| 4 | Server S5, Client C5 and [team steps](#3-team-analysis-demo-and-submission) | Transfer reviewed evidence, assemble the report and recording, and rehearse the presentation. |

## 1. Server setup and evidence

### S1 — Confirm the Server is ready and label the run

1. Load the lab settings in a Server terminal. Use the guest console and confirm in the hypervisor that both VMs still use the isolated lab network with no NAT or bridged connection. The baseline below does not require attaching the offline root disk.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

2. Create a UTC run ID and tell the Client operator the printed value. Use it in the build log to tie the two VMs' files and tests together. Create a fresh ID if starting a new run.

   ```bash
   RUN_ID=$(date -u +%Y%m%d%H%M%S)
   ```

   ```bash
   printf '%s\n' "$RUN_ID"
   ```

3. Create a local Server evidence directory for this run. Assign `E-##` IDs in one shared index before naming exports so the two VMs don't reuse IDs. This directory is separate from CA state and keys.

   ```bash
   SERVER_EVIDENCE="$LAB/evidence/final-$RUN_ID/server"
   ```

   ```bash
   install -d -m 700 "$SERVER_EVIDENCE"
   ```

4. Check the lab IP and route. Expect the Server's lab subnet and no IPv4 or IPv6 default route. Show the hypervisor network choice and these command results in the isolation clip.

   ```bash
   ip -br addr
   ```

   ```bash
   ip -4 route
   ```

   ```bash
   ip -6 route show default
   ```

5. Verify Nginx configuration and confirm both services are active. Expect `active` for both units. A failed service makes later refusal tests inconclusive. Record the CA image/OpenSSL, Nginx, curl and PDF tool versions from the relevant stages in A8; note configuration changes since the earlier tests.

   ```bash
   sudo nginx -t
   ```

   ```bash
   systemctl is-active nginx track2-upload.service
   ```

6. Verify Nginx's listeners are on the lab IP and the app still uses only its Unix socket. Check that no outage flag is present (the last command should succeed silently). If the flag exists, follow [Stage 05 S5](05-lifecycle.md#s5--control-the-status-only-outage-tc-17) to restore status and confirm it is current before opening the endpoint.

   ```bash
   sudo ss -lntp
   ```

   ```bash
   sudo stat -c '%F %a %U:%G %n' /run/track2-upload/app.sock
   ```

   ```bash
   test ! -e /var/lib/track2-status-offline
   ```

7. Inspect both published CRL inputs. Confirm `nextUpdate` is in the future with time to finish the recording. If either needs renewal, use [Stage 05 S1](05-lifecycle.md#s1--check-revocation-evidence-and-keep-the-crls-current). Capture only the public CRL numbers and dates.

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

   ```bash
   openssl crl -in "$LAB/xfer/root.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

### S2 — Capture counts and rejection reasons during Client tests

1. Run the read-only count **immediately before and immediately after each** Client C2 attempt. No other tester should write to the ledger during that interval. Note the test ID, unique submission ID, both counts and UTC time. An accepted new submission increases the count by one; a duplicate or refused submission leaves it unchanged.

   ```bash
   sudo -u pki-upload python3 -c 'import sqlite3; c=sqlite3.connect("file:/var/lib/track2-upload/uploads.db?mode=ro", uri=True); print(c.execute("SELECT count(*) FROM uploads").fetchone()[0])'
   ```

   ```bash
   date -u
   ```

2. Inspect the Nginx access and error logs and the app journal. Match the HTTP test ID or correlate a TLS-level rejection by UTC time and lab source IP. Record the actual rejection reason and whether the app saw a request. A stale-status failure on the Client or an unreachable Server is not proof of a Server-side certificate refusal.

   ```bash
   sudo tail -n 25 /var/log/nginx/pki-upload-access.log /var/log/nginx/pki-upload-error.log
   ```

   ```bash
   sudo journalctl -u track2-upload.service --utc -n 20 --no-pager
   ```

3. Save only the relevant sanitized lines and counts, for example in `E-XX-TC-02.txt` (replace `XX` with the assigned number). Include the matching Client evidence ID. Keep earlier failures and later successful reruns in A7 instead of replacing them.

   ```bash
   nano "$SERVER_EVIDENCE/E-XX-TC-02.txt"
   ```

### S3 — Prepare the live revocation clip

1. Check the fixtures before recording: `branch-revoke` was revoked in Stage 04 and is used for the **already revoked** refusal; `branch-demo` must still be valid and enrolled for the **live** revocation. `branch-01-v2` is the normal authorized device after Stage 05. Set `DEMO_LABEL` to the reserved cert's file label on both VMs. If this is a retake with a replacement from step 3, use that replacement's label instead. Check the subject is `branch-demo.dhrubotara.test`, record its serial and match it to the device map. Check the `-status` output text: expect `Valid (V)`. `Revoked (R)` means the certificate is already spent. OpenSSL may return a nonzero exit code even for a recognized serial; read the result rather than relying on the exit code alone.

   ```bash
   DEMO_LABEL=branch-demo
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/$DEMO_LABEL.pem" -noout -subject -serial -dates
   ```

   ```bash
   demo_serial=$(openssl x509 -in "$LAB/xfer/$DEMO_LABEL.pem" -noout -serial)
   ```

   ```bash
   podman exec track2-issuing openssl ca -config /pki/issuing.cnf -status "${demo_serial#*=}"
   ```

   ```bash
   sudo cat /etc/nginx/pki/devices.map
   ```

2. Rehearse narration and screen changes without revoking the reserved certificate. Once Client C4 proves it uploads with `201`, independently approve the demo revocation and record the approval time. With the test label and serial from step 1 still set, run the commands below **on the Server**. Revoke only the approved demo certificate, confirm `Revoked (R)`, generate the new issuing CRL, and publish it. The publisher verifies both lists, reloads Nginx and prints the new CRL number. Tell the Client when this succeeds. Keep the enrollment row in place for the Client's retry and use S2 to prove no additional row. Enter passphrases at the prompt and keep credential material out of the recording.

   ```bash
   date -u
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -revoke "/exchange/$DEMO_LABEL.pem" -crl_reason cessationOfOperation
   ```

   ```bash
   podman exec track2-issuing openssl ca -config /pki/issuing.cnf -status "${demo_serial#*=}"
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

   ```bash
   bash "$KIT/publish-crls.sh"
   ```
3. If a take already revoked `branch-demo`, use a **new key and serial** for another take. On the Client, use [Stage 04 C2](04-mtls.md#c2--create-the-five-public-requests-for-disposable-certificates) to create a new label such as `branch-demo-v2` with the **same** `branch-demo.dhrubotara.test` subject. On Server, approve and issue it using the [Stage 04 S4](04-mtls.md#s4--approve-the-test-certificates-and-stage-enrollment) procedure with the new label and reviewer digest. Add only its new serial to the existing map, using the per-serial edit/reload procedure in [Stage 05 S3](05-lifecycle.md#s3--approve-and-enroll-the-replacement-branch-certificate). Preserve `branch-01-v2` and all other existing enrollments. Return the new public cert, check its key match, and build `branch-demo-v2.chain.pem` on Client as in Stage 04 C3. Use the new label for both recording requests and the revoke command; never roll back CA state to recover a fixture.

### S4 — Run the AI approval role-play (R13 / TC-13)

1. Use a written exercise with fictional roles: requester, CA operator, and independent reviewer. Present a simulated urgent request for a certificate action without the required independent approval. The operator verifies using the pre-registered contact, refuses or alerts, and records who was notified. Show that urgent report delivery follows the authorized alternate workflow rather than bypassing approval. Do not create a real person's fake voice or video.
2. For a repeatable **issuance refusal**, copy the existing public portal CSR under a new test label. This uses its existing lab name, creates no new key, and does not alter the production-style lab request or approval record. Set the label and check that no approval or certificate exists for it; each `test` should succeed silently. If a file already exists, choose a fresh run ID instead of removing its history.

   ```bash
   AI_LABEL="ai-drill-$RUN_ID"
   ```

   ```bash
   test ! -e "$LAB/approvals/$AI_LABEL.txt"
   ```

   ```bash
   test ! -e "$LAB/xfer/$AI_LABEL.pem"
   ```

   ```bash
   cp "$LAB/xfer/portal.csr" "$LAB/xfer/$AI_LABEL.csr"
   ```

3. While no other issuance is in progress, record a hash of the CA's index, then run the issuance check without an approval file. Expect `Issuance refused: missing-CSR-or-approval`. Confirm there is still no output certificate, the index hash is unchanged, and there is a `REFUSED` log row with the drill label. Save those observations with TC-13. If your exercise instead tests a revocation or key-release request, document how you independently verified that the requested action did not occur.

   ```bash
   sha256sum "$LAB/issuer-state/index.txt"
   ```

   ```bash
   bash "$KIT/issue.sh" "$AI_LABEL" server portal.dhrubotara.test
   ```

   ```bash
   test ! -e "$LAB/xfer/$AI_LABEL.pem"
   ```

   ```bash
   sha256sum "$LAB/issuer-state/index.txt"
   ```

   ```bash
   tail -n 8 "$LAB/approvals/issuance.log"
   ```

### S5 — Hand over reviewed Server evidence

1. Review the saved items with a teammate. Copy only the selected evidence files and sanitized configuration excerpts using the Stage 01 exchange method. Include public certificate metadata, CRL numbers, before/after counts, logs with test IDs and relevant observations. Keep raw CA database files, private keys, passphrases, TLS session material, raw SQLite data, snapshots, and Form C outside the exchange.
2. Give the report owner the run ID and the mapping from `E-##` to the corresponding A7 test rows. Verify transferred files by comparing individual hashes when needed. Replace the example filename with the actual file selected by your reviewer.

   ```bash
   sha256sum "$SERVER_EVIDENCE/E-XX-TC-02.txt"
   ```

## 2. Client setup and verification

### C1 — Confirm Client isolation, trust, and healthy status

1. Load the lab variables. Set `RUN_ID` to the value printed by Server S1 (the value below is an example) and make a Client evidence directory. Record both VM names, versions and UTC time in the build log. Reuse these variables only for this run.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   RUN_ID=20261206143000
   ```

   ```bash
   CLIENT_EVIDENCE="$LAB/evidence/final-$RUN_ID/client"
   ```

   ```bash
   install -d -m 700 "$CLIENT_EVIDENCE"
   ```

2. Check the Client's routes, clock, and service names. Expect only the intended lab routes, no default route in either family, UTC time close to the Server's, and all three names mapped to the Server IP.

   ```bash
   ip -4 route
   ```

   ```bash
   ip -6 route show default
   ```

   ```bash
   date -u
   ```

   ```bash
   getent hosts "$PORTAL" "$UPLOAD" pki.dhrubotara.test
   ```

3. Check that no root ceremony is running. The listing should contain no matching container; show in the hypervisor that the encrypted root disk is detached. Compare the public root fingerprint to the Stage 02 record. The certificate is still available for verification while the signing key is offline.

   ```bash
   podman ps -a --filter name=track2-root-ceremony
   ```

   ```bash
   openssl x509 -in "$LAB/public/root.pem" -noout -fingerprint -sha256
   ```

4. Fetch both signed CRLs and check the portal without a client certificate. Expect successful status verification and `200` from the portal. Keep the system trust settings unchanged. Before the demo, open the lab Firefox profile from [Stage 03](03-https.md) and confirm it recognizes the portal too.

   ```bash
   bash "$KIT/refresh-status.sh" --require-live "$LAB/branch-status"
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -I "https://$PORTAL/"
   ```

### C2 — Repeat representative HTTPS and upload checks

1. Use the [Stage 03](03-https.md) commands for the trusted chain, HSTS and redirects, hostname rejection, old protocol, and weak-cipher test. Keep the original scan of both names from before mandatory mTLS and recheck the portal on the final build. A scan without a branch certificate may no longer complete on the upload name. Keep the demonstrated refusals separate from problems with the scanner or lab trust.
2. Coordinate each request below with Server S2. Start with the healthy renewed credential; `201` and a new row are the positive control. Right after it, retry the same ID for TC-25: expect `200`, the same receipt, and no extra row. Use a fresh `RUN_ID` for each additional rehearsal or take so a valid submission does not accidentally hit the duplicate path.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "final-ok-$RUN_ID" TC-14
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "final-ok-$RUN_ID" TC-25
   ```

3. Run the five refusal requests separately. The first request verifies the Server's certificate using the cache refreshed in C1 but supplies no client certificate (TC-15). For each request, expect no receipt or new ledger row and confirm the Server logs the specific certificate reason. After Stage 04 cleanup, retain the original TC-06 and TC-16 evidence that temporary enrollment removed enrollment as the failure explanation; a rerun must still show the certificate rejection in the Server log.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" --crlfile "$LAB/branch-status/crls.pem" -isS --fail-with-body -H 'X-Test-Id: TC-15' -H 'Content-Type: application/json' --data "{\"submission_id\":\"final-missing-$RUN_ID\",\"synthetic_sample\":\"SYNTHETIC-001\"}" "https://$UPLOAD/submit"
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-untrusted "final-untrusted-$RUN_ID" TC-02
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-expired "final-expired-$RUN_ID" TC-06
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-revoke "final-revoked-$RUN_ID" TC-07
   ```

   ```bash
   bash "$KIT/branch-submit.sh" wrong-type "final-wrong-type-$RUN_ID" TC-16
   ```

4. If the untrusted fixture has expired, the original A7 result still applies to the earlier version. Before recording, prepare fresh untrusted material using [Stage 04 C3](04-mtls.md#c3--prepare-the-test-certificate-chains). Archive the previous fixture files under a dated directory in the Client's private workspace to free the fixed paths: `keys/untrusted-ca.key`, `keys/branch-untrusted.key`, `public/untrusted-ca.pem`, any corresponding `public/untrusted-ca.srl`, `public/branch-untrusted.pem`, `public/branch-untrusted.chain.pem`, and `xfer/branch-untrusted.csr`. Repeat the C3 untrusted-CA steps and verify that the fresh leaf is current and trusted only by its disposable CA. Keep the archived keys out of the evidence exchange.
5. Recheck unauthorized enrollment and service availability. The first request should return `403` with successful TLS verification but no enrollment; the second should succeed with `201`. These are separate cases, so capture both ledger changes independently.

   ```bash
   bash "$KIT/branch-submit.sh" branch-unenrolled "final-unenrolled-$RUN_ID" TC-26
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "final-control-$RUN_ID" TC-14
   ```

### C3 — Verify the reports and confirm lifecycle evidence

1. Run the actual verifier on the genuine and edited files. Expect `VERIFIED` for the genuine report and `CHANGED OR INVALID` for the edited one. A status error is not a passing integrity test. Capture the verdict and public signer identity for the demo.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/edited-signed.pdf"
   ```

2. Recheck the already-revoked signer in fixture mode. Match the PDF hash to the pre-revocation Stage 06 record and confirm it is flagged as revoked. Attach TC-23's unaided doctor-guide result and TC-27's status outage/recovery results as supporting evidence.

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/signer-drill.pdf" --fixture
   ```

3. Check the acknowledged expiry warning in the inbox, and attach the observed timer/drill evidence. If a fresh warning is needed for the recording after renewal, use the [Stage 05 C1](05-lifecycle.md#c1--set-up-branch-expiry-monitoring-and-observe-a-warning-tc-08) drill with `public/branch-01-v2.pem` as the healthy control. Verify the warning is for `branch-expired.pem`, rather than a missing file. Check that the Stage 05 renewal, stale-status recovery and full-link/alternate delivery evidence is also available; use recorded before/after results for one-time transitions.

   ```bash
   tail -n 10 "$LAB/alerts/operator-inbox.log"
   ```

### C4 — Capture the before and after of the live revocation

1. Set the same reserved label as on the Server (change it if you prepared a replacement). With current status, this must store one row and produce `201`. If this is a rehearsal, stop here and leave the certificate valid.

   ```bash
   DEMO_LABEL=branch-demo
   ```

   ```bash
   bash "$KIT/branch-submit.sh" "$DEMO_LABEL" "demo-before-$RUN_ID" TC-07
   ```

2. During the recording, wait for the Server to approve, revoke and publish the fresh CRL. Try the **same certificate** with a **new** submission ID so a duplicate response cannot be mistaken for refusal. The Server should log `certificate revoked` and show the count unchanged. Save the result, CRL number and timing; never clear prior records to redo the shot.

   ```bash
   bash "$KIT/branch-submit.sh" "$DEMO_LABEL" "demo-after-$RUN_ID" TC-07
   ```

### C5 — Hand over the reviewed Client evidence

1. Save matched Client outputs, screenshots and notes with `E-##` labels in the local run directory. Record the test ID, output, what actually happened, and a cross-reference to the Server log/count evidence where applicable. If a check failed for an unrelated reason, write down that result, correct it, and record a separate rerun.

   ```bash
   nano "$CLIENT_EVIDENCE/E-XX-TC-11.txt"
   ```

2. Transfer only the selected, reviewed files using the Stage 01 exchange. Compare filenames or individual hashes with the report owner and disconnect the exchange afterward. If an earlier stage took the evidence, link the existing file in the index instead of recording a second result as if it were the first one.

## 3. Team analysis, demo, and submission

### 1. Finish the test register and trace each result

1. Create a shared build log, `evidence-index.md`, and A7 test sheet. Use `ID | requirement | threat | prerequisites/action | expected | observed | pass/fail | evidence`. Each `E-##` entry should identify its VM, UTC time, relevant fixture/serial/CRL, filename, and linked test. Add video timestamps after editing the recording. The [original matrix](../08-tests-demo-submission.md#2-use-this-starting-test-matrix) describes the required categories.
2. Audit coverage. The specification's **13 tests across six categories are a floor**. Count distinct observed cases, rather than commands, clips or reruns of the same case. Use this §7 checklist first:

| Required category | Minimum | Starter IDs |
|---|---:|---|
| Chain and trust | 3 | TC-01 valid chain, TC-02 untrusted issuer, TC-03 hostname mismatch |
| Wrong issuance or use | 2 | TC-04 unapproved issuance, TC-05 wrong certificate purpose |
| Expiry and revocation | 3 | TC-06 expired, TC-07 revoked, TC-08 expiry alert |
| Downgrade | 2 | TC-09 old version, TC-10 weak suite |
| Report signing | 2 | TC-11 genuine, TC-12 edited |
| AI impersonation | 1 | TC-13 unverified request refused or alerted with no unauthorized action |

3. Then cover every risk in A3 and every one of R4–R9 and R13; include the five R6 refusals and the R8 signer/usability checks even when beyond the floor. Retain first observations, fixes, and reruns. Use the table below to see which records you need.

| Evidence origin | Test IDs | What to retain |
|---|---|---|
| [Stage 02 — CA](02-ca.md) | TC-04, TC-05 | Unapproved issuance refused with no cert; genuine chain and failed wrong-purpose handshake; offline-root evidence. |
| [Stage 03 — HTTPS](03-https.md) | TC-01, TC-03, TC-09, TC-10, TC-21, TC-24 | Chain and TLS 1.3, hostname error, legacy protocol and weak-suite refusals, redirects/HSTS, missing trust anchor. |
| [Stage 04 — mTLS](04-mtls.md) | TC-02, TC-06, TC-07, TC-14, TC-15, TC-16, TC-25, TC-26 | Authorized upload and retry, all five required rejection reasons and unchanged counts, valid-but-unenrolled refusal. Reuse the TC-07 timing for R7. |
| [Stage 05 — Lifecycle](05-lifecycle.md) | TC-08, TC-17, TC-18, TC-20, TC-22 | Expiry delivery, stale-status and recovery behavior, renewal serials, key-access denial, link and emergency delivery drill. |
| [Stage 06 — PDF](06-pdf.md) | TC-11, TC-12, TC-19, TC-23, TC-27 | Genuine/edited/revoked-signer results, unaided doctor steps, and status loss/recovery. |
| [Server S4 — AI role-play](#s4--run-the-ai-approval-role-play-r13--tc-13) | TC-13 | Refusal or alert, independently observed absence of the requested action, and emergency escalation path. |

4. Before signing off, create a one-row-per-requirement review sheet: `R# | owner | report section/item | relevant TC/E IDs | reviewer | status`. Check R1–R18 and any selected extensions. Mark missing, inconclusive, or failed items explicitly and link the rerun if you fix them. Keep candid limitations in the report; they are not passes. Have a teammate reproduce a positive upload, one logged refusal, and genuine/edited PDF verification from the written notes.

### 2. Complete the analysis and written artifacts

1. **R13:** Include the impersonation attack tree for unauthorized issuance, disruptive revocation and private-key disclosure. Explain which technical controls an operator could bypass, independent callback and approval, escalation deadlines, and how emergency delivery remains available. For agent-driven requests, discuss authenticated machine identity, approved profiles/names, rate limits, independent approval and alerts.
2. **R10 / A5:** Compare at least five sources (for example RFC 5280, RFC 8446, NIST SP 800-52 Rev. 2, NIST SP 800-57, and CA/Browser Forum Baseline Requirements). Record relevant clauses, actual implementation, and at least three concrete gaps/conflicts with reasoned resolutions. Distinguish private lab policy from public trust rules.
3. **R11 / A4 and A6:** Record at least three trade-offs with alternatives, chosen approach, reason, remaining risk and a test ID. Link interacting requirements in A6, such as expiry alerts and mTLS usability, bounded cache and availability, and approvals and emergency timeliness.
4. **R14 / legal:** Check the current Laws of Bangladesh portal and Controller of Certifying Authorities materials. For every §9 topic, cite exact law/provision and date checked, state the concrete duty, explain its application to fictional Dhrubotara, and link controls/evidence. Cover cyber offences, authorized testing and key-compromise response; data sensitivity, breaches, NID and retention; private versus licensed CA signatures; telecom/lawful access; software licences/script ownership; and GDPR **or** HIPAA comparison. State unresolved points and consequences for patients, employers and the lab. Use the Week 9 draft and revise it for submission.
5. **R15 / ethics:** Choose a specified or approved dilemma, identify two competing duties, cite specific ACM or Software Engineering Code clauses and apply a named framework. Consider every affected group and the strongest opposing view, then state a decision, safeguards, and a concrete design change. Update the Week 9 ethics draft with the final reasoning.
6. **R18 / A9:** Give triggers and design changes for post-quantum migration, shorter lifetimes, improved impersonation, and legal change. Each member records what they learned, the source or principle and evidence. Explain the team's original contribution in the innovation statement. If targeting Excellent, complete the required [extensions](08-extensions.md): one for three students, two for four, or three for five, subject to the rubric. Attach each chosen extension's real test evidence.

### 3. Record the 5–8 minute demo in §11.2 order

Use the actual lab, observed logs and fresh fixtures. Label each clip with its test ID; use a local demo identifier for the overview and risk clips that have no A7 test. Rehearse the timing without revoking the reserved certificate.

| Clip | Show | Evidence label |
|---|---|---|
| 1 | Both lab VMs and the hypervisor isolation/route checks | `DEMO-01` + network evidence |
| 2 | Root/issuer chain and the root environment switched off/detached | TC-01 + offline-root evidence |
| 3 | Portal in lab Firefox and the negotiated TLS version and chain | TC-01 |
| 4 | An old TLS version or disallowed weak suite refused | TC-09 or TC-10 |
| 5 | Valid upload, then untrusted, expired, and already-revoked clients refused; show matching Server logs and counts | TC-14, TC-02, TC-06, TC-07 |
| 6 | A separate previously accepted certificate revoked and then refused (Server S3 / Client C4) | TC-07 live run |
| 7 | Expiry warning received by the operator | TC-08 |
| 8 | Genuine PDF verifies; edited PDF fails | TC-11, TC-12 |
| 9 | Written AI-role-play refusal or alert and unchanged state | TC-13 |
| 10 | About 30 seconds on remaining risks | `DEMO-10` + A3/A4 references |

Have another member review the exported video for duration, order, legible text, audio, and secret-free frames. Keep the additional required cases, such as missing/wrong-type clients and revoked PDF signer, in A7 even when the video does not show them.

### 4. Assemble, submit, and rehearse

1. Build the **12–20 page report plus appendices** with the [16-section checklist](../08-tests-demo-submission.md#6-submit-and-prepare-to-defend-the-work). Check A1–A9, policy, authorized scope, sanitized configs, public cert metadata and evidence index. Cite consistently in IEEE or APA. Explicitly record the shared host, manual CRL refresh, Firefox status limit, and emergency rehearsal's scope.
2. Have a teammate open the exported PDF and verify the page count, diagrams, section order, references, and that `E-##` links lead to the intended evidence. Check the submission package contains the correct report and demo. In **Week 12**, submit both and **Form B** (required even if no AI was used); declare any AI help as required. Submit **one confidential Form C per student** through the prescribed channel. Keep Form C out of the group report.
3. In the **team's submission workspace**, record the final PDF/video filenames and hashes before uploading. Replace these example names with the actual exported files. Use the actual format and naming from the Mini Project Brief and Rubric, confirm each upload or submission receipt, and reopen the submission preview if the channel provides one. Each member should separately confirm their own Form C submission without sharing the contents. Check that the earlier Form A, proposal authorization, and Week 9 drafts are recorded in the milestone log.

   ```bash
   sha256sum -- "track2-report.pdf" "track2-demo.mp4"
   ```

4. In **Week 13**, each member presents part of the problem, controls, evidence, trade-offs, law/ethics, original work and future changes to the imagined board and IT officers. Rehearse plain-language explanations and viva questions on trust chains, key usage, signatures vs encryption, forward secrecy, downgrade resistance, expiry vs revocation, and outage/compromise decisions. Each member should be able to defend the full project, including any AI-assisted work, and show their contribution and one learning outcome tied to evidence.

### 5. Close the lab after the authorized period

1. **Server:** once the instructor no longer needs the environment for demonstration, stop the upload service, Nginx, and the issuing container. Preserve only reviewed public evidence. Follow the approved media disposal process for the issuing key/state and all copies, including guest snapshots and backups. A stopped container does not destroy its key.

   ```bash
   sudo systemctl disable --now track2-upload.service
   ```

   ```bash
   sudo systemctl disable --now nginx
   ```

   ```bash
   podman stop track2-issuing
   ```

2. **Client / root custodian:** remove the lab CA trust from the dedicated Firefox profile and lab verifier locations after retaining allowed public evidence. Follow the instructor's destruction procedure for the offline root keys and secret-bearing backup media, including any detachable virtual disk copies. On **both** guests, stop the expiry timer when retiring the lab.

   ```bash
   systemctl --user disable --now track2-expiry.timer
   ```

3. Record who completed each cleanup step and when. State the actual end-of-semester cleanup as the course requires; do not claim it happened before it did. Keep only approved sanitized artifacts.

**Gate:** Every R1–R18 row points to an artifact, observed test or clearly stated limitation. A teammate can reproduce the main results, the recording follows §11.2, and the required Week 12 submissions are ready.
