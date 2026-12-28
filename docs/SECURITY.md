# Security and scope

**Use a spare device on an isolated, trusted hotspot.** The reference target is a rooted Samsung Galaxy A9 SM-A920F with Magisk, Android 10 and Debian Bookworm ARM64. Rooting can erase data; an unsupported phone/kernel is a stop condition. This is a lab, not a hardened Internet gateway. Debian chroot shares the Android kernel and is not a security boundary. Keep SELinux enforcing; never set permissive to make a check pass. Do not expose the lab via WAN port forwarding. Keep ADB USB-only and trusted.

## Public defaults

- SSH is key-only, no root login, and USB loopback is the recovery path. Pin the A9 host key through USB before connecting. Only use keys unique to your lab and generated on their respective hosts.
- Firewall changes target the `swlan0` INPUT path for two service ports only. Android owns forwarding and NAT. Verify parser and live policy independently; a `RETURN` sends processing back to Android rules, not unconditional acceptance. Registered MACs and DHCP leases select IPs, not identity; SSH and mTLS are the authentication controls. Do not reuse an IP from a report to identify a client.
- Keep the CA signing key off the phone in encrypted offline storage, with a separate recovery copy. Transfer only CSRs and public certificates; generate leaf keys locally on their endpoints. TLS needs a SAN matching the address/name used by the client, a valid clock and the right EKU. A local name in a certificate is not DNS configuration. Do not use `curl -k`.
- Public startup/telemetry scripts do **not** change charging controls. Telemetry requires a dedicated `tmpfs`; the dashboard does not publish client IPs or raw dropped-packet sources. Keep the web root and the `live/` mount root-owned and non-writable by Debian web or login users. Do not make `/var/www/a9` an upload directory.
- `/files/` inherits mTLS and the server ACL; listing is disabled and direct files are read-only downloads with symlink checking. Leave it empty unless you explicitly share files. Every client allowed through both ACL and TLS sees the same file set; no tenant isolation. Never put keys, backups or a Git worktree there. Inspect any extra nginx paths before deployment.
- `a9-ai` refuses to run without a readable, plausible battery-temperature value and stops new runs at the configured threshold. This is only a check before inference, not a thermal cutoff for a running job. RAG context is untrusted text; do not execute model output or treat a correct demo answer as an accuracy guarantee.

## Failure and rollback

Keep USB SSH verified before changing hotspot state, policy or TLS. Confirm no existing `A9LAB_IN` chain belongs to another tool and no guard transaction is pending. The timer is a device-local safety aid and is not guaranteed across reboot, worker death, or changes from Android netd. Keep clients disconnected while testing. If the policy cannot be verified, do not publish services or enable boot hooks. Rehearse rollback with the `RETURN`-only hooks on a clean lab before allowing the watcher to manage live rules. For recovery, stop the lab watcher/service in the documented order and remove only its hooks/chain; never flush Android tables or restore a whole stale firewall snapshot. A staged config syntax test is not proof of persistence or connectivity.

## Reporting

Share reproducible synthetic inputs or redacted symptoms only. Do not attach raw logs, client identifiers, key files, firmware dumps, full device backups or certificate enrollment material. Report a suspected issue privately to the repository owner before posting data that could expose a live deployment.
