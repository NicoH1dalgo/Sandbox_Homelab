# Detection & Threat-Hunting Lab

A self-contained virtual lab for practising offensive techniques against a
deliberately vulnerable target while detecting them with a network IDS and an
endpoint hunting platform. Everything runs on one host, on an **isolated
network** with no route to the internet or the host LAN, so nothing here can
reach anything you don't own.

> ⚠️ **Isolation is the whole point.** Metasploitable is intentionally
> insecure and the endpoint simulations are deliberately "malicious-shaped."
> Keep every VM on the isolated segment, off NAT/bridged networking.

---

## What's in the lab

All machines sit on a single isolated segment inside the host hypervisor and
talk only to each other.

- **Kali Linux** — the attacker box, used for tooling and staging payloads.
- **Metasploitable** — the deliberately vulnerable target. Never exposed
  outside the lab.
- **Ubuntu + Snort** — a network sensor that sniffs the segment in promiscuous
  mode to catch attacks on the wire.
- **Windows endpoint** — a disposable client where endpoint-side scenarios
  (like the pastejacking test) are detonated.
- **Velociraptor server** — collects telemetry from the endpoint and runs the
  hunts and automated responses.

```
                 Host machine (hypervisor)
   ┌───────────────────────────────────────────────────────────┐
   │   isolated LAN  (no internet)                               │
   │                                                             │
   │   Kali ───▶ Metasploitable                                  │
   │     │                                                       │
   │     └── traffic sniffed ──▶ Snort sensor                    │
   │                                                             │
   │   Windows endpoint ──telemetry──▶ Velociraptor server       │
   └───────────────────────────────────────────────────────────┘
```

The idea: run something on the attacker or the endpoint, then see it get
picked up either on the network (Snort) or on the host (Velociraptor).

---

## What's in here

```
lab/
├── README.md                     ← you are here (lab overview)
└── pastejacking-response/
    └── README.md                 ← ClickFix/pastejacking detection + response
```

The `pastejacking-response/` module **builds on this environment** — it uses
the Windows endpoint and the Velociraptor server described above.

---

## House rules

- Snapshot every VM in a known-good state before a scenario, so you can roll
  back.
- Treat the Windows endpoint as disposable — the point is to detonate (benign)
  things on it and watch them get caught.
- Keep payloads pointed at loopback or lab addresses only. Nothing here should
  ever reach a real external host.
- If a VM genuinely needs updates, give it temporary, supervised internet
  access and take it away afterwards — never Metasploitable.
