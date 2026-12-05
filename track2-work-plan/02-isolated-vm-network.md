# 02 — Isolated VM network

**Requirements:** Lab setup and evidence rules (§6, §14); supports R1 and R4–R9.  
**Prerequisite:** The topology, names, and test scope are agreed in [stage 1](01-scope-design-proposal.md).  
**Result:** A repeatable two-VM setup with a distinct issuing CA container and a separately controlled offline root environment.

## 1. Prepare resources and tooling

- [ ] Check the host against the specification: hardware virtualization, at least **4 cores, 8 GB RAM, 40 GB free disk**, with **16 GB RAM preferred**. Assign CPU, memory, and disk to each VM with room for logs and snapshots.
- [ ] Select the hypervisor, guest OSes, container runtime, crypto/CA tooling, web server or reverse proxy, TLS scanner, network analyzer, PDF signing/verifying tool, and logging. Record versions, source, purpose, and limitations in A8.
- [ ] Confirm how trusted packages will be installed. If temporary network access is needed to install dependencies, disconnect it before generating keys or conducting tests; confirm the lab cannot route to public or campus targets.
- [ ] Create a dedicated place for a build log, public certificates, sanitized configs, and evidence. Keep private keys and CA state outside the evidence/export path.

## 2. Build the two guests and third instance

- [ ] Create and label `server-vm` and `client-vm`. Use a host-only or internal network, no public bridged adapter, and no public port forwarding.
- [ ] Record the chosen subnet, server and client IPs, and which ports each lab role needs. Reserve stable addresses so certificate status URLs and test evidence stay reproducible.
- [ ] On the Server VM, prepare an isolated **issuing CA container**. Give it dedicated CA storage, a distinct identity and container network, least necessary privileges, and no unnecessary host mounts or network exposure. Plan an explicit handoff for public certificates and status files.
- [ ] Prepare the offline root arrangement accepted in the proposal. One two-VM option is a short-lived root container run **with no network** inside a lab VM, backed by an encrypted removable or detachable volume. Stop the container and detach the root volume after root operations. Do not leave its volume mounted while running online CA/services. Document the shared-host limitation and show what is actually disconnected.

## 3. Set up names and time

- [ ] Configure lab-only name resolution (static host entries are sufficient for two VMs) for portal, upload, and status names. Record the exact names and where they resolve; use the same names in certificates and docs.
- [ ] Confirm both guests and the container have correct, consistent clocks. Record timezone or UTC conventions for cross-system logs and certificate validity.
- [ ] Limit listening ports/interfaces and keep service and CA storage separate. If administrative access is necessary, restrict it to the agreed lab path.

## 4. Check isolation and capture a baseline

- [ ] Confirm the client resolves the planned names and can reach an intended lab service or temporary test listener. Remove the temporary listener once you confirm connectivity.
- [ ] Inspect virtual adapters, routes, and listening interfaces to verify isolation; do not probe public or campus systems. Verify the CA’s administrative interface is not exposed to the simulated branch.
- [ ] Verify there is no lab root trust on the everyday host or browser. Plan to install only the public root in the relevant guest trust stores at stage 3.
- [ ] Take a baseline snapshot **before generating keys**. Treat any later secret-bearing VM images or backups like private keys; exclude them from submissions and shared evidence. Avoid snapshot rollback as a way to undo issuance or revocation because that could restore stale CA state.
- [ ] If capturing traffic, use only the isolated lab interface and synthetic data. Label the network overview and reachability/isolation evidence with `E-##` IDs.

**Exit gate:** Two VMs and a separate issuing container are identifiable, names and clocks agree, only intended lab connectivity exists, and the root environment can be disconnected. Continue with [03 — Certificate authorities](03-certificate-authorities.md).
