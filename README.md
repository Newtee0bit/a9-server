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

## Source excerpts

- [`examples/a9-log`](examples/a9-log): a single-writer log filter that summarizes repeated accept errors and rotates files at a size limit.
- [`examples/a9-ai`](examples/a9-ai): on-demand inference wrapper with a battery-temperature check when the sensor is readable.
- [`examples/a9-rag`](examples/a9-rag): keyword-based note retrieval with a bounded context. If no notes match, it falls back to the base model and says so on stderr.

The inference wrappers show the device integration and expect the original lab's runtime, paths, and model; the model and binaries are not distributed here. The logger can be tested independently with Perl:

```bash
logdir=$(mktemp -d)
printf '%s\n' 'accept: Invalid argument' 'accept: Invalid argument' | perl examples/a9-log "$logdir/a9.log"
cat "$logdir/a9.log"
```

## Scope

This is a public project walkthrough and a selection of scripts, not a device image or deployment guide. It intentionally excludes the private repository history, raw logs and screenshots, device registrations, firmware, backup archives, Vault contents, notes, and credentials. Temporary `EINVAL` still occurred in the last measured comparison. The recovery drill used disposable keys; migration of the production CA was deferred.
