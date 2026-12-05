# From two Linux Mint Xfce VMs to a working PKI

Open the [interactive lab guide](../../website/index.html) for offline navigation, checklists, search, and the downloadable kit.

Start here if both guests already boot to the Xfce desktop. Work through one stage at a time. The [original work plan](../README.md) is the requirements map; this directory is the implementation runbook. Get the Mini Project Brief and Rubric and follow it if it differs from either plan.

| Stage | What you will build or finish | Stop when… |
|---|---|---|
| [00 — Decisions and proposal](00-decisions.md) | Roles, diagrams, scoped authorization, certificate policy | The design is agreed and approval is recorded before the CA build |
| [01 — Configure the installed VMs](01-mint-network.md) | Mint packages, two static IPs, isolated network, public-file exchange | The VMs can reach each other but have no default route |
| [02 — Build the two CAs](02-ca.md) | Podman issuing CA, offline root, approvals, certificates, CRLs | The chain validates, the wrong certificate purpose is refused, the root volume is detached |
| [03 — Serve HTTPS](03-https.md) | Nginx portal, upload health URL, status URLs | The portal opens without a warning and uploads cannot store anything yet |
| [04 — Require client certificates](04-mtls.md) | Authorized uploads, test certificates and a storage ledger | A valid branch uploads; invalid clients cannot write |
| [05 — Operate the PKI](05-lifecycle.md) | Revocation, refresh, expiry alert, renewal, outage rehearsal | You can prove acceptance → revocation → rejection and demonstrate recovery |
| [06 — Sign and verify PDFs](06-pdf.md) | Signed, changed and revoked-signer PDFs; doctor instructions | A teammate can verify without your help |
| [07 — Test, document and submit](07-deliver.md) | Evidence matrix, AI role-play, laws/ethics, extensions and submission | Results, deliverables and limitations are traceable |

**Where to run commands:** **Both** means once on each VM, **Server** means the head-office VM, and **Client** means the branch/doctor VM. **Hypervisor** means the application on your real computer that controls the VMs. Commands assume you are using the Xfce terminal with Bash. In a new terminal start with `source "$HOME/pki-lab/lab.env"` once Stage 01 has created it. Unless a step says otherwise, stop and troubleshoot an unexpected error before pasting the next block. Files under [`kit/`](kit/) are ready-to-copy templates; copy that directory to `~/pki-lab/kit` on both VMs as explained in Stage 01.

| Component | Address / location | Tool |
|---|---|---|
| Server VM | `192.168.56.10/24` | Linux Mint Xfce |
| Client VM | `192.168.56.20/24` | Linux Mint Xfce |
| Patient portal | `https://portal.dhrubotara.test/` | Nginx, TLS 1.3 |
| Branch upload | `https://upload.dhrubotara.test/submit` | Nginx mTLS → private Unix socket → Python/SQLite |
| Public certificate status | `http://pki.dhrubotara.test:8081/issuing.crl` and `/root.crl` | Signed CRLs, hosted by Nginx |
| Issuing CA | Rootless Podman on Server, private network, no published ports | OpenSSL CA; local operator access |
| Offline root | Temporary network-disabled Podman container on disconnected Client; encrypted detachable storage | OpenSSL CA; instructor confirmation required |
| PDF verification | Client, separate from the browser trust store | pyHanko + lab verification script |

Mint **22.x** (Ubuntu 24.04 base) is the reference. Most steps apply on Mint 21.x; verify versions, particularly Nginx/OpenSSL TLS directives, Podman and Python packages, before continuing. The runbook stops at the lab boundary: use `.test` names and synthetic data; do not import the lab root on your everyday host. Some checklists require approvals, evidence and human judgment that the scripts cannot supply.
