# k3s-homelab

3-node HA k3s (embedded etcd) on openSUSE Leap 16 VMs, run by Flux from this repo.
README.md is the design and the rebuild runbook ("The Rites of Raising"): lore headings, plain-words notes.

## Layout
- `bootstrap/` by hand: Agama profiles `1_opensuse/k3sN.jsonnet`, k3s configs `2_k3s/`
- `clusters/homelab/` Flux entrypoint, one Flux Kustomization per layer
- `infrastructure/` cilium (`release/` = HelmRelease + values), gateway-api, ingress/traefik (`config/` = Middleware), cert-manager
- `archive/` first attempt, reference only, never deployed

## Run / verify
This machine (buildvm) has no route to the cluster LAN: the user runs cluster commands on node1 and pastes the output.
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

## Status (2026-12-01)
Done and verified on the live cluster:
- Fresh nodes from the trimmed Jsonnet profiles; k3s v1.36.4 with SELinux; Flux v2.9.5 with SOPS (age key `age17hph…`)
- Cilium 1.20.2 adopted by Flux; native routing + DSR (real client IP proven), API at 127.0.0.1:6444
- Traefik ×2; public gate .200, admin gate .201 with a VPN-only allowlist (192.168.113.0/24)
- cert-manager DNS-01 via DigitalOcean (token sealed); staging certificate issued
- `open-iscsi` back in the profiles (`iscsid` enabled at first boot)
- Trial by Fire passed: all three nodes rebuilt from the README alone; every Flux layer Ready; gate, DSR and
  allowlist tests passed again; both NICs bound by MAC (ens3 LAN, storage 10.15.15.2x reaches 10.15.15.1); iscsid active

Next, storage (decided: static iSCSI PVs, zvols managed by hand on the host):
- Host hyve00 (openSUSE 16): br-ext 192.168.69.1, br-strg 10.15.15.1. ZFS parent `issd/k3s-iscsi`.
- Profiles bind both NICs by MAC: NIC1 LAN 52:54:00:1e:1d:d0/d1/d2 (kernel name must stay ens3 for the L2 policy),
  NIC2 storage 52:54:00:15:15:20/21/22 at 10.15.15.20-22. iSCSI runs on the storage bridge (decided).
  Portal = 10.15.15.1:3260. Host firewall = static nftables `/etc/sysconfig/nftables.conf` (no firewalld):
  3260 accepted only on `iifname "br-strg"` from 10.15.15.20-22 (applied; the open/closed TCP check from a node is unconfirmed).
- Zvol `pg18-infra` (30G, contents disposable: format xfs) as target `iqn.2026-05.zfs.over.iscsi:k3s.pg18-infra`.
  Lockdown applied (confirmed by `targetcli ls`): no gen-acls, one ACL for the cluster initiator
  `iqn.2026-05.zfs.over.iscsi:k3s-cluster` with 1-way CHAP user `k3s` (password in the user's password manager), portal 10.15.15.1:3260 only.
  After the next host reboot, check the portal came back (targetcli may restore before br-strg has its IP).
- One shared PostgreSQL 18 on `pg18-infra` for Vaultwarden and Redmine (decided).
- k3s keeps `local-path` as the default StorageClass, so static PVs/PVCs need an explicit matching `storageClassName`.
- PVs set `initiatorName` to that cluster IQN (kubelet clones an iface per volume), `secretRef` with an explicit namespace,
  keys `node.session.auth.username/password`, xfs, Retain, `claimRef` pre-bound.
- Then: seal the CHAP Secret, `infrastructure/storage/` + its Flux Kustomization, a test pod that moves nodes, and a README "add a volume" procedure.

Open questions for the user:
- Vaultwarden host: `vaul.angelhost.eu` or `vault.`? Redmine: `rm.angelhost.eu`; old version and DB?

Later: Vaultwarden brings the first HTTPS listener (cert-manager `config.gatewayAPI.enabled`, Gateway annotation staging-first,
one listener per app since Traefik v3.7 has no ListenerSet, web→websecure redirect, README "Adding an app"); the Redmine
upgrade; admin-gate HTTPS; Flux 2.10.1 via `flux install --export`; revoke the bootstrap PAT.
