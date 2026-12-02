# k3s-homelab

3-node HA k3s (embedded etcd) on openSUSE Leap 16 VMs, run by Flux from this repo.
README.md is the design and the rebuild runbook ("The Rites of Raising"): lore headings, plain-words notes.

## Layout
- `bootstrap/` by hand: Agama profiles `1_opensuse/k3sN.jsonnet`, k3s configs `2_k3s/`
- `clusters/homelab/` Flux entrypoint, one Flux Kustomization per layer
- `infrastructure/` cilium (`release/` = HelmRelease + values), gateway-api, ingress/traefik (`config/` = Middleware), cert-manager, storage
- `apps/` workloads, one folder and one Flux Kustomization each: postgres (shared PostgreSQL 18), vaultwarden; apps `dependsOn` postgres
- `archive/` first attempt, reference only, never deployed

## Run / verify
This machine (buildvm, hostname `aicoder`) has no route to the cluster LAN: the user runs cluster commands on node1 and pastes the output.
- kustomize: `mise exec kustomize@5 -- kustomize build <dir>`
- Helm render: `podman run --rm --entrypoint sh docker.io/alpine/helm:latest -c 'helm repo add …; helm template …'`
- Schemas: `podman run --rm ghcr.io/yannh/kubeconform:latest -strict -summary` plus the datreeio CRDs-catalog schema location
- Agama profiles: `uv run --no-project --with jsonnet python -I -c 'import sys,_jsonnet; print(_jsonnet.evaluate_file(sys.argv[1]))' <file>`
- Secrets: `gitleaks git --staged`; sops via `mise exec sops@3` (sealing needs only the public key in `.sops.yaml`)

## Conventions
- A push to `main` is a deploy (Flux syncs it). Branch, validate, squash-merge, push; get the user's OK before risky pushes.
- Pin every version. Secrets only as `*.sops.yaml` (README: Sealing a Scroll).
- CRD types that arrive with a chart go in a separate Flux Kustomization with `dependsOn` (pattern: cilium-config, traefik-config).
- Gateway listeners use Traefik's inner ports: 8000 web, 8443 websecure, 8001 admin.
- Default deny for every pod (README: Walls Between the Halls): each component lists its flows in its own
  `network-policy.yaml`; a new chart host goes into `infrastructure/networking/policies/flux-system.yaml`.

## Status (2026-12-02)
Done and verified on the live cluster:
- Fresh nodes from the trimmed Jsonnet profiles; k3s v1.36.4 with SELinux; Flux v2.10.1 with SOPS (age key `age17hph…`)
- Cilium 1.20.2 adopted by Flux; native routing + DSR (real client IP proven), API at 127.0.0.1:6444
- Traefik ×2; public gate .200, admin gate .201 with a VPN-only allowlist (192.168.113.0/24)
- cert-manager DNS-01 via DigitalOcean (token sealed); staging certificate issued
- `open-iscsi` back in the profiles (`iscsid` enabled at first boot)
- Trial by Fire passed: all three nodes rebuilt from the README alone; every Flux layer Ready; gate, DSR and
  allowlist tests passed again; both NICs bound by MAC (ens3 LAN, storage 10.15.15.2x reaches 10.15.15.1); iscsid active
- Storage layer: static iSCSI PV `pg18-infra` (30G zvol) bound to `postgres/pg18-infra`; written on node1, read back on node2
  (xfs, SELinux-labelled). README "Carving a Crypt" = the add-a-volume procedure.
- PostgreSQL 18.7 StatefulSet (`apps/postgres/`, Flux ks `postgres` after `storage`) at postgres.postgres.svc:5432;
  uid 999, superuser password sealed, `--auth-host=scram-sha-256` (127.0.0.1 too). Ledgers: `vaultwarden` (TCP login proven).
  `apps/postgres/README.md` = how to add one; passwords via `\password`, never in SQL (a failed statement is logged).
- Walls (README: Walls Between the Halls), enforced since e4e53eb: Cilium default deny for every pod, same namespace too;
  flows per component in its `network-policy.yaml`, kube-system/flux-system in `infrastructure/networking/policies/` (ks
  `network-policies`); internet only to named hosts (toFQDNs); Flux's bundled NetworkPolicies deleted by patch; postgres
  open to namespaces labelled `postgres-access: "true"`. Dry run first (all verdicts recorded, nothing would drop);
  enforced, a scratch pod gets DNS and nothing else.

Storage facts:
- Host hyve00 (openSUSE 16): br-ext 192.168.69.1, br-strg 10.15.15.1, ZFS parent `issd/k3s-iscsi`, portal 10.15.15.1:3260.
  Firewall = static nftables `/etc/sysconfig/nftables.conf` (no firewalld): 3260 only on `iifname "br-strg"` from 10.15.15.20-22.
- NICs bound by MAC: LAN 52:54:00:1e:1d:d0/d1/d2 (must come up as ens3 for the L2 policy), storage 52:54:00:15:15:20/21/22 = 10.15.15.20-22.
- One initiator name `iqn.2026-05.zfs.over.iscsi:k3s-cluster` and one CHAP login `k3s` (password manager; sealed as
  `kube-system/iscsi-chap`) for every target `iqn.2026-05.zfs.over.iscsi:k3s.<zvol>`. kubelet clones an iface per volume.
- k3s keeps `local-path` as the default StorageClass: static PVs and their PVCs use `storageClassName: ""`.
- Unconfirmed: `targetcli saveconfig` after the ACL's missing `userid=k3s` was fixed by hand; the portal coming back
  after a host reboot (targetcli may restore before br-strg has its IP); the LAN-side 3260-closed check from a node.

pg18-infra was not blank: it held an old Alpine PostgreSQL 18 cluster (uid 70, Apr–Sep 2026) that `wipefs` on hyve00 did
not report; wiped on the user's decision. Why wipefs missed it is open (user to re-run it). README now says: peek from a pod.

Vaultwarden (README: Founding a Hall = any app with a DB, Raising Vaultwarden):
- f3b80a6 HTTPS on the public gate: listener `vault` (8443, vault.angelhost.eu), Certificate in traefik-config,
  plain-HTTP listener `from: Same` + one 301 redirect route. One listener per app (Traefik drops a whole listener on a bad cert).
- 99754e0 + e833999 (live): PV `vaultwarden` (10G zvol, target `k3s.vaultwarden`), bound by the app's claim.
- c2b9a3c (live 2026-12-02; it wrote /data, so the iSCSI/CHAP login works): Vaultwarden 1.37.5 StatefulSet (uid 1000, read-only
  root, :8080, *_FILE settings from the sealed `vaultwarden.sops.yaml`), PVC 10Gi, HTTPRoute with /admin behind a VPN
  ipAllowList Middleware, CNP (in: Traefik :8080; out: postgres :5432, internet 80/443 minus private ranges).
- DNS: A record → public IP; pfSense port forwards WAN 80/443 → .200 (no HAProxy: keeps the client IP) and a Resolver host
  override → .200. User reports it working from inside and outside. Unchecked: tables in the `vaultwarden` DB (vs. SQLite).
- Decided: vault.angelhost.eu on the public gate, /admin VPN-only; signups closed, invites from /admin; no mail; push via the
  EU relay (sees only IDs/timing); icons fetched by Vaultwarden itself (no third party gets the site list).
- User's hands left: check the production certificate (first production issuance here), the first account via /admin invite + two-step login; no real passwords before the backup.

Next: a backup of the Scriptorium (ZFS snapshots on hyve00 + nightly pg_dump) before real passwords move into Vaultwarden.

Open question for the user: Redmine at `rm.angelhost.eu`; its old version and DB?

Later: Redmine upgrade; admin-gate HTTPS; revoke the bootstrap PAT; Vaultwarden SMTP if wanted; CrowdSec (NOTES.md 2026-12-02).
