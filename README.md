# sluice

A CoreDNS resolver that blocks everything except approved domains.

| Domain | Answer |
|---|---|
| Approved | Its real address |
| Known bad | `0.0.0.0` |
| Anything else | `NXDOMAIN` |

The policy is in [`coredns/Corefile`](coredns/Corefile), and the approved names are in [`coredns/allowed.db`](coredns/allowed.db).

## Run

Requires Docker with Compose.

```bash
bash tests/run_egress.sh
```

The test queries the resolver from a private Docker network and checks all three cases. No host port is opened.

## Limits

- It does not stop clients that connect by IP address or use another resolver, such as DNS over HTTPS. Combine it with firewall rules.
- The domain lists are examples.
- Blocked lookups are not sent to a logging server.
- It does not forward queries or support DNSSEC.

## License

[MIT](LICENSE)
