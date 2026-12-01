# Notes

In-session findings outside the current task, drained by /handoff.

- 2026-12-01 09:27 — Let's Encrypt reuses a passed authorization for the same name and account for up to 30 days. A
  repeat test Certificate for an already-proven name skips DNS-01 entirely (no DigitalOcean API call, no nameserver
  check), so it proves nothing about that path. Test DNS-01 with a name never issued before.
