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
- Fresh nodes from the trimmed Jsonnet profiles; k3s v1.36.4 with SELinux; Flux v2.10.1 with SOPS (age key `age17hph…`)
- Cilium 1.20.2 adopted by Flux; native routing + DSR (real client IP proven), API at 127.0.0.1:6444
- Traefik ×2; public gate .200, admin gate .201 with a VPN-only allowlist (192.168.113.0/24)
- cert-manager DNS-01 via DigitalOcean (token sealed); staging certificate issued
- `open-iscsi` back in the profiles (`iscsid` enabled at first boot)
- Trial by Fire passed: all three nodes rebuilt from the README alone; every Flux layer Ready; gate, DSR and
  allowlist tests passed again; both NICs bound by MAC (ens3 LAN, storage 10.15.15.2x reaches 10.15.15.1); iscsid active
- Storage layer: static iSCSI PV `pg18-infra` (30G zvol) bound to `postgres/pg18-infra`; written on node1, read back on node2
  (xfs, SELinux-labelled). README "Carving a Crypt" = the add-a-volume procedure.

Storage facts:
- Host hyve00 (openSUSE 16): br-ext 192.168.69.1, br-strg 10.15.15.1, ZFS parent `issd/k3s-iscsi`, portal 10.15.15.1:3260.
  Firewall = static nftables `/etc/sysconfig/nftables.conf` (no firewalld): 3260 only on `iifname "br-strg"` from 10.15.15.20-22.
- NICs bound by MAC: LAN 52:54:00:1e:1d:d0/d1/d2 (must come up as ens3 for the L2 policy), storage 52:54:00:15:15:20/21/22 = 10.15.15.20-22.
- One initiator name `iqn.2026-05.zfs.over.iscsi:k3s-cluster` and one CHAP login `k3s` (password manager; sealed as
  `kube-system/iscsi-chap`) for every target `iqn.2026-05.zfs.over.iscsi:k3s.<zvol>`. kubelet clones an iface per volume.
- k3s keeps `local-path` as the default StorageClass: static PVs and their PVCs use `storageClassName: ""`.
- Unconfirmed: `targetcli saveconfig` after the ACL's missing `userid=k3s` was fixed by hand; the portal coming back
  after a host reboot (targetcli may restore before br-strg has its IP); the LAN-side 3260-closed check from a node.

Next: the shared PostgreSQL 18 for Vaultwarden and Redmine (decided: plain StatefulSet, official image, 1 replica) on PVC
`postgres/pg18-infra`. Namespace `postgres` and that PVC exist, applied by hand for the storage test: put identical manifests
in git (RWO, storageClassName "", volumeName pg18-infra, 30Gi) so Flux adopts them. PGDATA in a subdirectory of the mount.

Open questions for the user:
- Vaultwarden host: `vaul.angelhost.eu` or `vault.`? Redmine: `rm.angelhost.eu`; old version and DB?

Later: Vaultwarden brings the first HTTPS listener (cert-manager `config.gatewayAPI.enabled`, Gateway annotation staging-first,
one listener per app since Traefik v3.7 has no ListenerSet, web→websecure redirect, README "Adding an app"); the Redmine
upgrade; admin-gate HTTPS; revoke the bootstrap PAT.
