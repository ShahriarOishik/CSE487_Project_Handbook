# CSE487 Track 2 — Two-VM PKI work plan

**Already installed two Linux Mint Xfce VMs?** Start with the [Mint implementation runbook](mint-runbook/README.md). It adds VM-specific commands, copy-ready templates, and checks for each stage below.

Use this as the group’s build order and handoff checklist. Each stage lists prerequisites, small tasks, concrete evidence, and a gate to check before starting the next dependent stage. The source is `../CSE487_Track2_PKI_Project_Specification_Students_Fall2026.docx`; the **Mini Project Brief and Rubric** takes precedence if it differs.

## Start here

| Order | Work plan | Result |
|---|---|---|
| 1 | [Scope, design, and proposal](01-scope-design-proposal.md) | Agreed topology, policies, threat model, and work assignments |
| 2 | [Isolated VM network](02-isolated-vm-network.md) | Two VMs and an issuing CA container, reachable only in the lab as intended |
| 3 | [Certificate authorities and profiles](03-certificate-authorities.md) | Offline root, online issuing CA, and a verifiable certificate hierarchy |
| 4 | [HTTPS portal and upload service](04-https-services.md) | Trusted HTTPS and a proven TLS policy |
| 5 | [Mutual TLS for branch uploads](05-branch-mutual-tls.md) | Accepted authorized uploads and logged rejections with no data stored |
| 6 | [Revocation, expiry, renewal, and outages](06-certificate-lifecycle.md) | Revocation enforced, expiry alert observed, renewal and outage workflows exercised |
| 7 | [PDF signing and verification](07-pdf-signing.md) | Genuine, edited, and revoked-signer results a reader can distinguish |
| 8 | [Final tests, demo, and submission](08-tests-demo-submission.md) | Traceable test evidence, recorded demo, report, and viva preparation |

**Default order:** 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8. You can start PDF signing after stage 3 while someone else builds HTTPS and mTLS. Finish its revoked-signer test after stage 6, and complete both stages before the final test run. Start test design in stage 1 and collect results throughout.

## Agreed lab layout

| Component | Role |
|---|---|
| **Server VM** | HTTPS portal and upload endpoint; public-to-the-lab certificate status publication; report generation and signing |
| **Issuing CA container inside the server VM** | Separate running lab instance with restricted CA state; issues leaf certificates and publishes revocation information |
| **Client VM** | Plays the branch device, a patient browsing the portal, and a doctor verifying a PDF |
| **Offline root environment** | Separate network-disabled environment, opened only for root CA operations. See [stage 2](02-isolated-vm-network.md) for how it fits within the two-VM limit. |

The issuing container adds a third lab instance but shares a host and kernel with the services. State that limitation in the proposal and confirm the offline-root arrangement with the instructor. Use synthetic data, lab-only `.test` names, and a host-only or internal network; trust the lab root only in lab VMs. Keep keys and passphrases out of evidence, submissions, chats, repositories, and AI tools.

## Milestones and work in parallel

| Week | Deliverable or practical target |
|---|---|
| 2 | Submit Form A; establish roles, scope, and the first inventory/threat entries. |
| 4 | Submit proposal with testing authorization; obtain approval to continue. Aim to have the isolated setup and certificate policy ready for the CA build. |
| 7 | Ungraded checkpoint: show the threat model and first working controls. Aim to demonstrate the chain and HTTPS; show mTLS if ready. |
| 9 | Submit legal and ethical drafts. Start researching them before the technical build ends. |
| 10–11 | Close test coverage, complete the AI role-play, and finish selected extensions if targeting Excellent. |
| 12 (S24) | Submit the report, 5–8 minute demo, Forms B and C, and supporting evidence. |
| 13 (S25–S26) | Presentation and viva. Every member presents and can explain the full system. |

At kickoff, assign an owner and a reviewer to each stage. Use a shared work table (`task | owner | reviewer | due | evidence`) and record what each person learned in A9. Have a teammate reproduce each major check from the written notes.
