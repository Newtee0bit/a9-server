# A9-Server · Portable Network Security Lab

**Portfolio project by Tee (Newtee0bit).** Repurposing a Samsung Galaxy A9 as a local Linux service host and network security lab.

Android remains the host OS and handles Wi-Fi tethering and NAT. Debian ARM64 runs in a chroot for SSH, Git, and an nginx dashboard. The chroot shares Android's kernel. USB SSH provides a recovery path independent of the hotspot.

```text
Wi-Fi uplink → Android tethering/NAT → Hotspot clients
                                         │
                                  Stateful INPUT filter
                                    ├─ SSH / Git
                                    └─ HTTPS / mTLS dashboard & file vault
USB ADB → loopback SSH → recovery access
```

## What I built and tested

| Area | Evidence from the device |
| --- | --- |
| Service reliability | Netlink-driven shutdown and an acknowledgement before removing firewall rules. In one run before and one after the change, time from the watcher reading the event to the marker immediately before nginx `TERM` went from **0.82 s to 0.10 s**. Counted `EINVAL` log messages, including suppressed repeats, went from **218,519 to 28,588**. This was not a CPU benchmark. |
| Stateful firewall | An unregistered Wi-Fi profile could reach the Internet but timed out on SSH and HTTPS; kernel logs and the DROP counter confirmed the filter handled the traffic. The registered profile was restored afterward. Both profiles ran on the same notebook sequentially, not simultaneously. |
| Mutual TLS | The dashboard and file vault returned HTTP **200** with the registered client certificate. The vault returned HTTP **400** without a client certificate; this is distinct from a firewall timeout. |
| Recovery | Recovered a config snapshot and independently cloned a Git bundle. Tested SSH and mTLS with disposable credentials in an isolated lab. This does not establish full-device recovery. |
| Edge AI | On-demand Qwen2.5-0.5B inference with `llama.cpp`, plus a keyword-based retrieval wrapper for local notes. A live test answered which port the lab uses for HTTPS. That single answer is not an accuracy benchmark. |

## Reproduce it on your own device

1. Read the [security boundaries and recovery precautions](docs/SECURITY.md).
2. Follow the [manual reproduction guide](docs/REPRODUCE.md) for USB SSH, the hotspot lifecycle, firewall validation, mTLS, and optional Git/AI.
3. Run `./tests/check.sh` from the repo root to verify firewall fixtures, script syntax, and a logger smoke test without a phone.

| Source | Purpose |
| --- | --- |
| [`debian/scripts/`](debian/scripts/) | Chroot launcher, SSH bootstrap, Netlink watcher, AP service manager, dashboard, mTLS/SSH templates, logging, health and on-demand AI/RAG |
| [`network/firewall/`](network/firewall/) | IPv4/IPv6 policy sync, guard and rollback, read-only drift checks, parser preview, and tests |
| [`docs/`](docs/) | Setup gates, local configuration requirements and security limitations |

## Public edition vs. device deployment

The public edition includes the active core implementation through Phase 22, with safer defaults where configs differ: you select the USB device locally, battery controls are not changed, client IPs and raw drop sources are omitted from telemetry, and the Vault does not list files. The original device is not modified by this edition. This publication revalidates host tests, not a fresh end-to-end install of this exact tree. The hardware results above are from the original lab, not promises for other devices or configurations.

The repository does not distribute private deployment history, registry contents, raw logs, firmware, model binaries, model weights, backups, Vault files, RAG notes, or credentials. Temporary `EINVAL` still occurred in the last measured run. The recovery drill used disposable keys; migration of the production CA was deferred. This is a local lab, not a production Internet-facing gateway.
