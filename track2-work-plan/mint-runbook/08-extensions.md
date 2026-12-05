# Optional Excellent-band extension routes

Choose the required number for your group size (3 → 1, 4 → 2, 5 → 3). Use the chosen extension pages below. Each has its own Server and Client steps and an observed result to save. Use the Mint 22.x reference setup and complete the core build first. Prefetch extra packages during Stage 01 before dropping NAT. If you already copied the kit, transfer the new extension files under `kit/extensions/` to the guests before starting.

The checks below correspond to §4.2 of the Track 2 specification. Record each selected extension's versions, observed results and evidence ID in Stage 07. Mint's systemd timers (X1/X4), filesystem append-only protection (X4), and guest-to-guest network behavior must be checked in your own lab. For X3, the specification accepts a documented tool limitation with the inventory and migration plan completed.

## X1 — Automatic short-lived ACME renewal

[X1 Server and Client guide](extensions/x1-acme.md) — `step-ca`, Certbot and a systemd timer; show a real serial change without interrupting tested HTTPS requests.

## X2 — Token-backed issuing key

[X2 Server and Client guide](extensions/x2-token.md) — SoftHSM, on-token key generation and signed leaf verification; prove the token key is non-extractable through PKCS#11.

## X3 — Post-quantum readiness

[X3 Server and Client guide](extensions/x3-pq.md) — inventory the cryptography, test a hybrid handshake if supported, and plan the signature transition.

## X4 — Append-only issuance log and alert

[X4 Server and Client guide](extensions/x4-audit.md) — collect from a disposable CA's issuance archive into an append-only log; show a real out-of-policy certificate raising an alert.

## X5 — Short-lived SSH user certificates

[X5 Server and Client guide](extensions/x5-ssh.md) — run a certificate-only SSH listener and prove valid and expired user-certificate outcomes.

## X6 — OCSP stapling under link loss

[X6 Server and Client guide](extensions/x6-ocsp.md) — serve and verify a staple; measure new connections during healthy and failed responder conditions and after recovery.
