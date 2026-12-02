# Notes

In-session findings outside the current task, drained by /handoff.

- 2026-12-01 09:27 — Let's Encrypt reuses a passed authorization for the same name and account for up to 30 days. A
  repeat test Certificate for an already-proven name skips DNS-01 entirely (no DigitalOcean API call, no nameserver
  check), so it proves nothing about that path. Test DNS-01 with a name never issued before.
- 2026-12-02 20:06 — DigitalOcean took ~20 min to serve a DNS-01 TXT record (vault.angelhost.eu, production run):
  presented 18:46:25 UTC, served by ns1-3 from ~19:06 UTC; no incident on status.digitalocean.com. In between, ns1-3
  answered NXDOMAIN for the TXT but NOERROR/NODATA for other types at the same name. cert-manager just waits ("not yet
  propagated"); Let's Encrypt is asked only after the self-check passes, so no rate limit burns. Check from outside with
  queries straight to ns1-3.digitalocean.com before suspecting the walls or pfSense.
- 2026-12-02 20:20 — Protection idea (user to look at later): CrowdSec with the engine on pfSense ("Large" setup:
  Local API + firewall bans for every port, no cluster resources burned on banned IPs) and only a log processor in the
  cluster (Vaultwarden failed logins + Traefik access logs via the Kubernetes API datasource), registered to pfSense's
  LAPI (cscli lapi register / machines validate). pfSense alone can't see login brute force (inside TLS, in app logs).
  A WAF (CrowdSec AppSec) would have to sit at Traefik. Needs: no RAM disk for /var on pfSense; LAPI listening on LAN
  only; a wall opening agent → 192.168.69.254 LAPI port; LAN + VPN ranges whitelisted; Traefik access logs on; a test
  that a forged X-Real-IP doesn't change the IP Vaultwarden logs. Undecided: community blocklist (online) or offline.
