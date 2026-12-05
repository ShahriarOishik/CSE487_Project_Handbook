# 08 — Final tests, demo, and submission

**Requirements:** R10–R18 and consolidation of R1–R9; specification §§7–14.  
**Prerequisites:** The controls in stages 2–7 are demonstrable. Test planning, evidence gathering, and law/ethics work begin earlier.  
**Result:** The group can trace every requirement to its evidence, submit the report and demo, and explain the design individually.

## 1. Prepare the test run

- [ ] Record the VM, tool, and configuration versions. Verify isolation and current status data. Label positive and disposable fixtures before testing; avoid reusing a revoked fixture as a valid baseline.
- [ ] In A7, record `ID | Requirement | Threat | Setup and action | Expected | Observed | Evidence`. Link each A3 risk to at least one test, and cover each of R4–R9 and R13. Add tests where your threat model or design introduces a scenario not listed below.
- [ ] For every negative upload case, capture client failure, the rejection log, and proof storage did not change. Run positive controls close to negative cases so a general outage cannot look like a successful security test.
- [ ] Label screenshots and sanitized logs `E-01`, `E-02`, etc. Record the observation before marking pass/fail. If a fix changes the outcome, keep both the first result and the rerun.

## 2. Use this starting test matrix

The specification’s **13 tests** are a floor across six categories, not a cap. The first block covers the category minima; the second adds cases needed for particular requirements and design decisions. Keep, extend, or renumber the IDs to match your A3 and A7 records.

| ID | Category / requirement | Expected result |
|---|---|---|
| TC-01 | Chain/trust · R4/R5 | Server presents the right leaf and intermediate; the trusted client accepts the correct hostname. |
| TC-02 | Chain/trust · R6 | Upload with a client certificate from a separate lab CA is rejected and logged; nothing stored. |
| TC-03 | Chain/trust · R5 | Client rejects a hostname not listed on the server certificate. |
| TC-04 | Wrong issuance · R4 | A request without required approval is refused or raises the required alert; the outcome is recorded. |
| TC-05 | Wrong type · R4 | A trusted branch-client-only cert cannot authenticate as a TLS server. |
| TC-06 | Expiry · R6 | Upload with an expired, otherwise acceptable branch certificate is refused and logged; nothing stored. |
| TC-07 | Revocation · R6/R7 | A previously accepted branch cert is rejected within the policy window after revocation; log and record count prove it. |
| TC-08 | Expiry warning · R7 | A known expiry condition triggers an alert delivered to the designated operator. |
| TC-09 | Downgrade · R5 | An old protocol version is refused. |
| TC-10 | Downgrade · R5 | The lab scan and connection check show a disallowed weak suite cannot be negotiated; record how protocol exclusions affect the result. |
| TC-11 | Report signing · R8 | The authentic signed PDF verifies with the expected signer. |
| TC-12 | Report signing · R8 | The edited PDF is shown as invalid or modified and is not accepted as the original. |
| TC-13 | AI impersonation · R13 | An urgent unverified request is blocked or alerted; it does not result in an unauthorized certificate action or key release. |

| ID | Additional coverage | Expected result |
|---|---|---|
| TC-14 | Authorized upload · R6 | A valid device generates one receipt and one stored record. |
| TC-15 | Missing client cert · R6 | Connection or upload is refused and logged; nothing stored. |
| TC-16 | Wrong client cert type · R6 | Trusted server-only cert is rejected for client authentication and logged; nothing stored. |
| TC-17 | Status source unavailable · R7 | When only the status source fails, fresh/stale status follows the documented policy and recovery is visible. |
| TC-18 | Renewal · R7 | Replacement cert works after deployment; its serial and old certificate disposition are recorded. |
| TC-19 | Revoked PDF signer · R8 | The verifier flags the revoked-signer case under the stated timestamp/status policy. |
| TC-20 | Key protection · R9 | A non-authorized service account cannot read the chosen private key; evidence records the access result without displaying key material. |
| TC-21 | HTTPS controls · R5 | Both lab hosts redirect HTTP to HTTPS and include HSTS on HTTPS responses. |
| TC-22 | Branch link outage · R7/R11 | The tested alternate emergency-report workflow has a recorded outcome, time, and limitations. |
| TC-23 | Doctor usability · R8 | A non-technical tester follows the guide and distinguishes genuine from altered reports. |
| TC-24 | Untrusted HTTPS issuer · R5 | A lab verifier without the lab root refuses the portal certificate; restoring the intended trust store restores access. |

## 3. Finish the AI-driven threat task

- [ ] Draw the impersonation attack tree for wrong issuance, disruptive revocation, or private-key disclosure. Explain which controls rely on approval and therefore could fail if a staff member trusts an impersonator.
- [ ] Document the normal and emergency paths: independent verification using an existing contact, separate approval roles, time-bounded escalation, logging, and policies that keep keys on their designated devices. Weigh these steps against the need to act quickly for medical emergencies.
- [ ] Run a **written role-play** using fictional roles only. Present an urgent request missing the required independent approval; record the refusal or alert and check that no unauthorized action occurred. Optionally demonstrate that a properly verified request proceeds. Do not create fake voice or video of any real person.
- [ ] Explain how the controls would adapt to better impersonation and automated certificate requests, including how agents would prove their identity and stay within approval policy.

## 4. Finish parallel analysis and any extensions

- [ ] **R10 / A5:** Compare at least five standards/guides. Resolve at least three concrete gaps or conflicts and explain which rules are relevant to a private lab versus publicly trusted PKI.
- [ ] **R11 / A4:** Finalize at least three trade-offs; include alternatives, reasons, residual risks, and test IDs. Use **A6** to show how requirements affect each other.
- [ ] **R14 / legal:** Answer all Section 9 topics: cyber offences/testing authorization/key-compromise response; data sensitivity, security, breaches, retention and NID; digital signature recognition and licensed CAs; telecoms/lawful access; software licences and ownership; and GDPR or HIPAA comparison. Check titles and text in the Laws of Bangladesh portal and current Controller of Certifying Authorities materials. Cite concrete duties, map them to controls, and state open issues. Draft due Week 9.
- [ ] **R15 / ethics:** Pick a specified or approved dilemma, cite specific clauses of the ACM or Software Engineering code, and apply one named ethical framework. Weigh affected groups and an opposing position; end with a decision, safeguards, and a concrete design change. Draft due Week 9.
- [ ] **R18:** Provide triggers and concrete changes for post-quantum migration, shorter certificate lifetimes, AI impersonation, and legal change. Finish A9; each member should have specific learning entries tied to evidence.
- [ ] If targeting **Excellent**, complete the required number of extensions: **1 / 2 / 3** for groups of **3 / 4 / 5**. Options are X1 ACME renewal, X2 token-backed CA key, X3 post-quantum readiness, X4 issuance log with alerting, X5 short-lived SSH certificates, and X6 OCSP stapling under simulated link loss. Give each chosen extension a test and an evidence reference. Decide early if one changes a core architecture choice; do not delay the core test run for it.

## 5. Record the demo in the required order (5–8 minutes)

1. Show the lab and its isolation.
2. Show the certificate chain and that the root is offline.
3. Open the portal over HTTPS; show the chain and negotiated version.
4. Show an old-version or weak-suite connection refused.
5. Show a valid branch upload, then untrusted, expired, and revoked certificates rejected and logged.
6. Revoke a separate previously accepted test certificate, then show its rejection.
7. Show an expiry warning.
8. Verify a genuine PDF and show an edited copy failing.
9. Show the AI-driven threat test.
10. Spend about 30 seconds on remaining risks.

Label clips with test IDs. Use the actual controls and logs; prepare disposable fixtures so the first revoked-cert demonstration and the live revocation step do not conflict. Never display private keys or passphrases.

## 6. Submit and prepare to defend the work

- [ ] **R16 / report:** Submit a **12–20 page PDF plus appendices**. Use all 16 sections in order: (1) executive summary, (2) system/diagrams/assets, (3) stakeholders, (4) threat model and risks, (5) AI threat, (6) security design, (7) standards and gaps, (8) design decisions, (9) implementation, (10) testing, (11) legal, (12) ethics, (13) interactions and innovation, (14) adaptation and reflection, (15) resources/limits/conclusion/contributions, (16) references and appendices.
- [ ] Attach the applicable A1–A9 tables, sanitized configurations, public certificate metadata, evidence, and Form B. Credit sources consistently in IEEE or APA. In the innovation statement, identify the group's own work and what it improves. Explain practical consequences of forged and unavailable reports.
- [ ] Submit Week 12 deliverables: report, recording, **Form B even if no AI was used**, and **confidential Form C, one per student**, via the required channels. Keep Form C out of shared reports.
- [ ] **R17 / presentation:** Rehearse in Week 13 format for the imagined board and IT officers. Every member presents. Explain certificates, trust, and revocation in plain language; cover trade-offs, law/ethics, original contributions, and future changes.
- [ ] **Viva:** Each member practices explaining chain validation, purpose checks, signature vs. encryption, TLS forward secrecy and downgrade resistance, outage trade-offs, CA compromise, legal/ethics reasoning, and what they personally built and learned.
- [ ] At semester end, remove lab trust and destroy lab CA keys as required. Plan how to record completion without retaining secret-bearing backups or snapshots; state the cleanup in the report as required without claiming an action before it is done.

**Exit gate:** All R1–R18 requirements have an owner and evidence or a candid limitation; the demo matches §11.2; the group can reproduce the main results; and all due artifacts are ready. Return to the [work-plan index](README.md).
