#!/usr/bin/env bash
# sluice DNS egress proof. Bring up the CoreDNS policy on a private compose
# network and query it from a client on that same network (no host port is
# published). The policy must:
#   * resolve approved destinations (allowlist)
#   * sinkhole known-bad domains to 0.0.0.0
#   * refuse everything else with NXDOMAIN (default deny)
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

COMPOSE=(docker compose)
CLIENT=nicolaka/netshoot@sha256:a20c2531bf35436ed3766cd6cfe89d352b050ccc4d7005ce6400adf97503da1b

cleanup() { "${COMPOSE[@]}" down -v >/dev/null 2>&1; }
trap cleanup EXIT

echo "== starting the sluice resolver =="
"${COMPOSE[@]}" up -d

CID="$("${COMPOSE[@]}" ps -q dns)"
NET="$(docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}' "$CID")"

dig_status() { # <name> -> DNS rcode (NOERROR/NXDOMAIN/...)
  docker run --rm --network "$NET" "$CLIENT" \
    dig +noall +comments "$1" A @dns 2>/dev/null | sed -n 's/.*status: \([A-Z]*\).*/\1/p' | head -1
}
dig_answer() { # <name> -> first A record address
  docker run --rm --network "$NET" "$CLIENT" \
    dig +short "$1" A @dns 2>/dev/null | head -1
}

echo "== waiting for the resolver to answer =="
ready=""
for _ in $(seq 1 30); do
  if [[ "$(dig_status api.allowed.corp)" == "NOERROR" ]]; then ready=1; break; fi
  sleep 1
done
if [[ -z "$ready" ]]; then
  echo "  resolver did not become ready"; "${COMPOSE[@]}" logs dns | tail -20; exit 1
fi

PASS=0; FAIL=0
ok()  { echo "  PASS: $1"; PASS=$((PASS+1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL+1)); }

echo
echo "== allowlist: approved destinations resolve =="
[[ "$(dig_answer api.allowed.corp)"     == "10.0.0.10" ]] && ok "api.allowed.corp -> 10.0.0.10" || bad "api.allowed.corp did not resolve to 10.0.0.10"
[[ "$(dig_answer updates.allowed.corp)" == "10.0.0.20" ]] && ok "updates.allowed.corp -> 10.0.0.20" || bad "updates.allowed.corp did not resolve"

echo
echo "== blocklist: known-bad domains are sinkholed to 0.0.0.0 =="
for d in c2.evil.example exfil.badguy.example sub.malware.test; do
  [[ "$(dig_answer "$d")" == "0.0.0.0" ]] && ok "$d sinkholed to 0.0.0.0" || bad "$d was not sinkholed"
done

echo
echo "== default-deny: unapproved names are refused (NXDOMAIN) =="
for d in random.internet.example telemetry.vendor.example pastebin.example; do
  [[ "$(dig_status "$d")" == "NXDOMAIN" ]] && ok "$d denied (NXDOMAIN)" || bad "$d was not denied"
done

echo
echo "=============================================="
echo " sluice egress policy: ${PASS} passed, ${FAIL} failed"
echo "=============================================="
[[ "$FAIL" -eq 0 ]]
