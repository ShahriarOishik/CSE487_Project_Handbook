# 07 — PDF signing and verification

**Requirement:** R8 (PDF signing and verification); uses R4 profiles, R7 status, and R9 key controls.  
**Prerequisites:** Stage 3 signer profile and public chain. Stage 6 is needed to complete the revoked-signer test.  
**Result:** A non-technical verifier can distinguish intact, modified, and revoked-signer reports using the chosen lab workflow.

## 1. Choose the signing and verification model

- [ ] Choose **one certificate per pathologist** or **one for the organization**. Document who can approve/sign, what identity the signature establishes, accountability, revocation scope, and the operational cost of the choice.
- [ ] Choose a PDF signing tool and a verifier that can display document integrity, signature trust, and revocation status. Validate compatibility with your chosen certificate profile and status format. Record versions and limits in A8.
- [ ] Decide whether to use trusted timestamps. Document how a timestamp affects historical validation after certificate expiry or revocation and which validation policy you will use in the lab. Do not assume a local signing-time field is a trusted timestamp.
- [ ] In the legal section, distinguish lab technical verification from legal recognition under current Bangladeshi law. Document when a real deployment might require a licensed CA; use no real identities, health data, or public certificates in this lab.

## 2. Produce controlled test reports

- [ ] Make a clearly labeled synthetic report with a fake reference ID and no real patient data. Save an unsigned source, a signed original, and separate test copies; preserve the original for positive tests.
- [ ] Sign only after the fictional pathologist approval step. Protect the signer private key and restrict signing to the chosen user or service. Include the appropriate public chain information for verification.
- [ ] Prepare a visibly edited copy that changes report content after signing. Use a tool/workflow where this change is reported as invalid or an unauthorized modification, and check that the reader can tell the difference from the original.
- [ ] Prepare the revoked-signer case with a **disposable** signing certificate. Establish the expected result before testing: for example, verify it before revocation, revoke and publish status, then recheck under your current-status policy. If trusted timestamps are in use, distinguish a signature made before revocation from one made after revocation or with an untrusted signing time; document which scenario the test demonstrates.

## 3. Write and test the doctor’s instructions

- [ ] Write a one-page guide: open the original PDF in the selected viewer, open its signature panel, check the expected signer and document integrity, and review trust/revocation status. Explain what to do if the document is changed, untrusted, revoked, or status is unavailable.
- [ ] Supply lab verifier trust setup as a separate IT step. Doctors should not be asked to click through a trust warning or trust an unknown certificate attached to a forwarded file. A signature image, screenshot, or printed copy is not an electronically verifiable signed PDF.
- [ ] Ask a non-technical tester to follow the guide unaided for genuine and modified copies. Record what they saw, where they hesitated, and what was clarified after the trial.
- [ ] Capture the valid, modified, and revoked-signer statuses with evidence IDs. Record verifier version, trust configuration, and freshness of revocation information; avoid screenshots of private keys or passphrases.

**Exit gate:** The signed original verifies, the changed copy fails, the revoked-signer case is flagged under the stated policy, and a non-technical tester can follow the guide. Continue with [08 — Final tests, demo, and submission](08-tests-demo-submission.md).
