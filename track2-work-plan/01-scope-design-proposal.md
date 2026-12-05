# 01 — Scope, design, and proposal

**Requirements:** R1–R3; design inputs for R4–R9, R10–R11, R13–R15, and R18.  
**Prerequisite:** Read the track specification and consult the Mini Project Brief and Rubric.  
**Result:** The team agrees what to build, how it will be tested, and which design choices it needs to defend.

## 1. Agree on the project scope

- [ ] Register 3–5 members (Form A, Week 2). Assign owners for PKI, services, testing/evidence, and report/legal/ethics, combining roles as needed.
- [ ] Agree on three lab workflows: a patient opening a portal page, a branch device submitting a synthetic upload, and a doctor verifying a synthetic PDF. Keep the applications as small as possible while preserving these workflows.
- [ ] Record what differs from a real deployment: three real-world branches versus a representative lab client VM, production public trust versus a lab trust store, and production separation of services versus a shared server VM.
- [ ] Write testing authorization for your own team’s isolated lab. Record the authorized systems, target names, people, test period, permitted activities, exclusions, and approval route. Include it in the Week 4 proposal; obtain approval before proceeding beyond the proposal milestone.

## 2. Draw the system and agree on names

- [ ] Draw the **intended real deployment**: central Dhaka lab, three branches, patient and doctor access, pathologist workflow, report delivery, and remote administration. Mark where health data, identifiers, and reports flow.
- [ ] Draw the **lab deployment**: Server VM, issuing CA container, Client VM, and offline root environment. Draw direction arrows for browser requests, uploads, certificate requests/issuance, CRL or OCSP access, and signed PDF verification.
- [ ] Mark trust boundaries and where **every kind of key and certificate** resides. Mark which components can read private keys and which need only public certificates or revocation records.
- [ ] Reserve names such as `portal.dhrubotara.test`, `upload.dhrubotara.test`, and `pki.dhrubotara.test`. Pick exact status URLs before issuing certs. Record protocol, ports, service owner, and expected source for every connection.
- [ ] Ask the instructor to confirm that the issuing container is the third instance and that the network-disabled root arrangement meets the offline-root requirement. Record the answer in the proposal or decision log.

## 3. Fill in assets, stakeholders, and threats

- [ ] **A1:** Inventory at least **15 assets**, including CA and leaf keys, certificates, the issuance database, revocation records, logs, portal data, signed reports, and backups. Record owner, location, confidentiality/integrity/availability, and protection.
- [ ] **A2:** Record at least **8 stakeholder groups** and **3 conflicts** with a design response. Use the scenario’s groups: patients, doctors, pathologists, branch/front-desk staff, IT, management, employers/clients, and regulators/law enforcement.
- [ ] **A3:** Apply STRIDE at each trust boundary. Draw two attack trees: `get a trusted portal certificate` and `make a forged report look genuine`. Cover wrong issuance, acceptance of expired/revoked certificates, downgrade, and at least one of key theft, untrusted-certificate interception, or hostname mismatch.
- [ ] For every threat, record likelihood, impact, risk rating, planned control, and test ID. Pick and document a rating scale the team will apply consistently.
- [ ] Start the separate AI impersonation analysis: identify whose authority could be imitated, what actions need verification, which controls depend on approval, and how an urgent legitimate request should proceed.

## 4. Decide enough to build consistently

- [ ] Draft the **certificate policy (maximum 3 pages)**. Decide profiles, algorithms/key sizes, names, validity, allowed uses, approvers, and key owners. For the portal, choose TLS 1.3 by default and document any justified TLS 1.2 need.
- [ ] Decide how to serve the old branch PC without weakening the portal or upload endpoint. For example, plan an approved modern workstation for uploads and document the staff workflow.
- [ ] Design how emergency reports remain available within **one hour, 24/7**, during branch-link failure. Distinguish branch upload delay from availability of an already-approved report. Identify an authenticated alternate route, who activates it, and what happens if central staff have not received the sample registration. Queueing alone does not deliver a report during an outage.
- [ ] Decide how each relying component handles unavailable or stale revocation information. Separate the central upload verifier’s check of a branch certificate from the branch’s check of a server certificate and a doctor’s PDF validation.
- [ ] Start **A4** with at least three trade-offs: old PC support, certificate lifetime vs. IT workload, and revocation behavior under link failure. Record alternatives, choice, reasons, residual risk, and linked test. Begin **A5** with at least five standards/guides and work toward at least three reasoned gap/conflict resolutions.

## 5. Prepare the proposal and ongoing records

- [ ] Include both diagrams, lab isolation, milestones, initial threat list, technology choices, emergency plan, ownership, and the testing authorization statement in the Week 4 proposal.
- [ ] Create the shared **A6** interaction matrix, **A7** test sheet, **A8** resources register, and **A9** learning log. Use repeatable IDs: `R#`, `T-##`, `TC-##`, `E-##`, and build-log IDs. In A8, record why each tool was selected and its limits.
- [ ] Schedule the Week 9 legal/ethics draft and split responsibilities early. Reserve time for the Week 7 checkpoint and for reproducing controls before recording the demo.

**Exit gate:** All members can explain the topology and scope. The group has a proposal ready for approval, a named owner for each stage, starter A1/A2/A3/A4/A5 artifacts, and test IDs attached to planned controls. Continue with [02 — Isolated VM network](02-isolated-vm-network.md).
