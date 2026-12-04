# sluice

**A default-deny DNS egress policy that proves — in CI — it resolves the allowlist, sinkholes the blocklist, and refuses everything else.**

Most data exfiltration and C2 traffic starts with a DNS lookup. `sluice` is a
CoreDNS egress resolver built the way an egress firewall should be — **deny by
default** — and it ships with a test that queries it on a private network and
checks all three behaviours hold:

```
approved destination (allowlist) ─► resolves to its real address  → ALLOW
known-bad domain (blocklist)      ─► 0.0.0.0 (dead end)            → SINKHOLE
anything else                     ─► NXDOMAIN                      → DENY
```

CI brings the resolver up on a throwaway compose network, queries it from a
client on that same network, and asserts every case. No host port is published,
so it is safe to run next to anything already listening on the machine.

## The policy

[`coredns/Corefile`](coredns/Corefile), in priority order:

1. **Allowlist** — a zone (`allowed.corp`) served authoritatively from
   [`coredns/allowed.db`](coredns/allowed.db). Approved names resolve to their
   real addresses.
2. **Sinkhole** — a zone-scoped template maps any name under a blocked domain
   (`evil.example`, `badguy.example`, `malware.test`, and every subdomain) to
   `0.0.0.0`, so a compromised host that looks one up reaches nothing.
3. **Default deny** — a catch-all template returns `NXDOMAIN` for everything
   not explicitly allowed or sinkholed.

## Run it

Requires Docker + the Compose plugin.

```bash
bash tests/run_egress.sh
```

Expected tail:

```
 sluice egress policy: 8 passed, 0 failed
```

## Layout

```
coredns/Corefile      the egress policy (allow / sinkhole / default-deny)
coredns/allowed.db    the allowlist zone (approved destinations)
docker-compose.yml    CoreDNS on a private network, no host port
tests/run_egress.sh   the proof: allowlist resolves, blocklist sinkholed, rest denied
.github/workflows/    CI: the egress proof + shellcheck
```

## Limits (what this does and does not prove)

- **DNS policy is one layer, not a cage.** It stops name resolution for
  unapproved destinations; it does not stop a client that already has an IP, or
  one that resolves names by some other means (DoH/DoT to an external resolver,
  hard-coded IPs). Pair it with egress IP filtering and by blocking outbound
  DoH/DoT so clients must use this resolver.
- **The allow/block lists here are fixtures.** Real deployments drive the
  allowlist zone and the sinkhole list from an asset inventory and a threat feed;
  the point of this repo is the *policy shape* (default-deny with explicit
  allow and sinkhole tiers) and a test that proves it behaves.
- **Sinkholing to `0.0.0.0` blackholes, it does not observe.** A production
  sinkhole usually points at a logging collector instead, so lookups of bad
  domains become detections. That is an easy swap in `allowed.db` / the template.
- **No DNSSEC / upstream recursion.** The resolver is authoritative for its own
  policy only; it intentionally does not forward, because forwarding is what a
  default-deny egress resolver must not do for unapproved names.

## License

MIT — see [LICENSE](LICENSE).
