# k3s-homelab

### *The Chronicle of the Iron Triumvirate*

> *In the grim darkness of the home network, there is only YAML.*

Three iron servers stand in a cold rack. Beyond the walls the internet howls, and its Messengers of Chaos knock day and night: bots, port scanners, crawlers, and once in a while a friend who wants to see your photos. This repository holds the laws that bind those three servers into one Kubernetes realm.

A tireless servant named Flux reads these laws every minute and enforces them. Change something in the realm by hand and Flux puts it back the way the book says. Write a new law, commit it, and within minutes the realm obeys.

This is my second campaign. The first one lies in [`archive/`](archive/), kept for reference and as a warning to the young.

**You don't need to speak Kubernetes to read this.** Every piece of lore comes with a *Plain words* note, and the [Lexicon](#lexicon-for-the-uninitiated) at the end explains the jargon.

---

## The Prophecy

Four oaths bind this realm. Every choice in this book serves one of them.

**I. The Triumvirate shall not fall to a single blade.**
Three nodes rule as equals. They share one memory, the etcd ledger, and every decision needs two of the three voices.

> *Plain words:* a 3-node k3s cluster where every node is a control-plane server with embedded etcd. Any one node can die and the cluster keeps working.

**II. The Book is the Law.**
Whatever the realm holds, the book holds first. Burn the realm to the ground and the book raises it again, stone by stone.

> *Plain words:* GitOps. Git is the single source of truth. You should be able to wipe all three nodes and rebuild the same cluster from this repo plus a short runbook.

**III. One Gate for the World.**
The Messengers of Chaos approach through one gate, and the Gatekeeper sees each Messenger's true face.

> *Plain words:* all public traffic enters through a single IP, `192.168.69.200`, served by Traefik. The firewall forwards ports 80/443 there and nowhere else. Traefik must see the real client IP so it can log and filter by it.

**IV. A Hidden Postern for the Wardens.**
The dashboards that command the realm open to the Wardens alone, through a small door the Messengers can't reach.

> *Plain words:* admin dashboards live on a separate IP, `192.168.69.201`. The firewall never forwards internet traffic to it, and an IP allowlist guards it from the inside as well.

---

## The Dramatis Personae

| Lore name | Real name | Its duty |
|---|---|---|
| The Outer Wall | pfSense (`192.168.69.254`) | Router and firewall. Forwards internet ports 80/443 to the Public Gate. Also holds the Rallying Stone, a virtual IP (`192.168.69.10`) that new nodes use to find the cluster. |
| The Iron Triumvirate | `node1`, `node2`, `node3` (`.20`, `.21`, `.22`) | Three openSUSE Leap 16 VMs. Each runs the full control plane and also carries workloads. A second NIC on the storage bridge (`10.15.15.20`–`.22`) reaches the ZFS host at `10.15.15.1` for iSCSI volumes. |
| The Crown | [k3s](https://k3s.io) | A small but complete Kubernetes distribution, shipped as one binary. |
| The Shared Ledger | embedded etcd | The cluster's database. Every node keeps a copy, and a write needs 2 of 3 nodes to agree. |
| The Weaver of Veins | [Cilium](https://cilium.io) | Pod networking (the CNI), service load balancing (it replaces kube-proxy), the LoadBalancer IPs `.200` and `.201`, which it announces on the LAN, and the walls between pods (network policy). |
| The Unsleeping Inquisitor | [Flux](https://fluxcd.io) | The GitOps engine. Watches this repo and applies it to the cluster. |
| The Sealed Scrolls | [SOPS](https://github.com/getsops/sops) + [age](https://github.com/FiloSottile/age) | Encrypts secrets so they can live in git. Only you and the cluster hold the key. |
| The Charter of Gates | [Gateway API](https://gateway-api.sigs.k8s.io) | The Kubernetes standard for describing gates (`Gateway`) and the roads behind them (`HTTPRoute`). |
| The Gatekeeper | [Traefik](https://traefik.io) | Reverse proxy. Receives traffic at the gates and sends each request down the right road. |
| The Undercroft | ZFS over iSCSI on `hyve00` (`10.15.15.1`) | Persistent storage. Each volume is a ZFS zvol on the hypervisor, exported as an iSCSI target on the storage bridge only. kubelet logs in with the cluster's one initiator name and a CHAP password, and the volume follows its pod to whichever node runs it. |
| The Scriptorium | [PostgreSQL](https://www.postgresql.org) 18 (`postgres.postgres.svc:5432`) | The one database server every app writes to, each app with its own database and role. It keeps its records on the Undercroft's `pg18-infra` volume. |
| The Reliquary | [Vaultwarden](https://github.com/dani-garcia/vaultwarden) (`https://vault.angelhost.eu`) | The password vault behind every Bitwarden app. The vault is encrypted on your devices; the server keeps only ciphertext, in its own ledger in the Scriptorium. |
| The Herald | [cert-manager](https://cert-manager.io) | Fetches TLS certificates from the Oracle and renews them before they expire. |
| The Distant Oracle | [Let's Encrypt](https://letsencrypt.org) | Free certificate authority. Grants a certificate to anyone who proves they own the domain. |
| The Messengers of Chaos | the internet | Everyone and everything that knocks on ports 80/443. |
| The Wardens | you, through the VPN (`192.168.113.0/24`) | The only souls allowed through the Postern. |

---

## The Map of the Realm

```
     THE WILDS (internet)                         THE INNER KEEP (your LAN)
     Messengers of Chaos                          The Wardens
             │                                            │
             │ ports 80/443                               │
   ┌─────────▼──────────┐                                 │
   │   THE OUTER WALL   │                                 │
   │   pfSense  .254    │                                 │
   │  80/443 ──► .200   │                                 │
   │ Rallying Stone .10 │                                 │
   └─────────┬──────────┘                                 │
             │                                            │
      192.168.69.200                               192.168.69.201
      THE PUBLIC GATE                            THE WARDENS' POSTERN
             │                                            │
   ┌─────────▼────────────────────────────────────────────▼─────────┐
   │             TRAEFIK, the Gatekeeper (2-3 soldiers)             │
   │  Gateway "public" ──► apps     Gateway "admin" ──► dashboards  │
   └────────────────────────────────┬───────────────────────────────┘
                                    │  soldiers and apps live on any node
           ┌────────────────────────┼────────────────────────┐
      ┌────▼────┐              ┌────▼────┐              ┌────▼────┐
      │  node1  │              │  node2  │              │  node3  │
      │   .20   │◄────────────►│   .21   │◄────────────►│   .22   │
      └─────────┘              └─────────┘              └─────────┘
          THE IRON TRIUMVIRATE: one shared etcd ledger, 2 of 3 must stand
```

A Messenger knocks on the Outer Wall. The Wall passes it to `.200`, the Public Gate. Cilium answers for that IP on the LAN and carries the Messenger to a Traefik soldier, who reads the Charter and sends it down the right road to an app. A Warden skips the Wall and walks straight to the Postern at `.201`.

---

## The Three Circles of Creation

The realm rises in three circles. Each circle stands on the one below it.

| Circle | What | Raised by | Written in |
|---|---|---|---|
| 0. The Foundation | the OS and k3s | your own hands, once per node | `bootstrap/` |
| 1. The Veins | Cilium | your hands **once**, then Flux forever | `infrastructure/networking/cilium/` |
| 2. The Keep and all above | Gateway API, Traefik, cert-manager, storage; then the Scriptorium and the apps | Flux alone | `clusters/`, `infrastructure/` and `apps/` |

### The Riddle of the Veins

Flux serves the realm from inside it, as ordinary pods. Pods can't breathe without a network, and the network is Cilium. So Flux can't summon Cilium: Flux can't wake until Cilium already runs.

We break the riddle with **the Oath of Fealty**:

1. You install Cilium by hand on a newborn cluster, with the values file **from this repo** and the chart version **from this repo**.
2. Later, Flux finds a `HelmRelease` named `cilium` in `kube-system`. A Helm release with that name already lives there, so Flux takes command of it.
3. Same values and same version mean the handover changes nothing. From that moment Cilium answers to Flux, and you change Cilium through git like everything else.

> *Plain words:* a manual `helm install` bootstraps the CNI, then Flux adopts the existing Helm release. Both read the same `values.yaml`. Flux gets it through a ConfigMap that kustomize generates from that file, so the two installs can never drift apart.

One more seal guards the Weaver. If the `cilium` HelmRelease ever vanished from git, Flux would uninstall Cilium. The network would die, Flux would die with it, and nobody would be left to repair the realm. So the HelmRelease bears the mark `kustomize.toolkit.fluxcd.io/prune: disabled`, and Flux refuses to destroy it.

### The Two Scrolls of the Crown

k3s reads its settings from `/etc/rancher/k3s/config.yaml`. We keep two versions in `bootstrap/2_k3s/`:

- **`config-init.yaml`** carries `cluster-init: true` and founds a brand-new realm. Use it **once in the life of the cluster**, on the very first node.
- **`config-server.yaml`** carries `server: https://192.168.69.10:6443`, the Rallying Stone. Every other install uses it, a rebuilt node1 included.

Mind the second rule. Rebuild node1 with the init scroll and it founds a second, empty realm beside the first. The Triumvirate splits.

Both scrolls share the rest of their runes:

| Setting | Why |
|---|---|
| `flannel-backend: none`, `disable-network-policy: true` | Cilium weaves the network and enforces network policy, so k3s brings none of its own. |
| `disable-kube-proxy: true` | Cilium handles Service load balancing in eBPF. |
| `disable: [traefik, servicelb]` | We summon our own Traefik through Flux, and Cilium hands out LoadBalancer IPs. |
| `selinux: true` | The nodes run SELinux. This flag extends its protection to containers. |
| `token-file: /etc/rancher/k3s/token` | The join token stays in a file on the node, never in git. |
| `tls-san: [192.168.69.10]` | The API certificate stays valid when you reach it through the Rallying Stone. |

---

## The Order of Summoning

Flux raises the upper circles in a fixed order. Each step waits until the steps it depends on report healthy (`dependsOn` plus `wait: true`).

```
cilium ──► cilium-config ──► traefik ──► traefik-config ──► (apps)
   │                            ▲
   │        gateway-api ────────┘
   │
   ├──► network-policies
   ├──► cert-manager ──► cert-manager-issuers ──► traefik-config (above)
   └──► postgres ──► vaultwarden (after traefik too)
           ▲
storage ───┘
```

| Step | What rises | What it waits for |
|---|---|---|
| `cilium` | the Weaver, now under Flux command | nothing, it goes first |
| `cilium-config` | the IP pool (`.200` to `.219`) and the L2 announcement policy | `cilium`: these are Cilium's own resource types, so they exist only after Cilium runs |
| `network-policies` | the floor of the [Walls Between the Halls](#walls-between-the-halls): default deny for every pod, plus the walls of `kube-system` and `flux-system` | `cilium`: network policies are Cilium's own type |
| `gateway-api` | the Charter: Gateway API CRDs v1.6.1 | nothing |
| `traefik` | the Gatekeeper, both gates and its walls | `gateway-api` for the Charter, `cilium-config` for its IPs |
| `traefik-config` | the Postern's inner guard (the VPN-only allowlist on the admin entrypoint) and the certificates of the Public Gate's HTTPS listeners | `traefik`: `Middleware` is Traefik's own type, installed with its chart; `cert-manager-issuers` for the certificates. Kept apart from `traefik`, so a slow certificate never holds up the Gatekeeper |
| `cert-manager` | the Herald and its walls | `cilium`: its network policy is a Cilium type |
| `cert-manager-issuers` | the roads to the Oracle, staging and production | `cert-manager`: `ClusterIssuer` is cert-manager's own type |
| `storage` | the Undercroft's volumes (static iSCSI PersistentVolumes) and the sealed CHAP login kubelet uses for them | nothing: PersistentVolume and Secret are core types |
| `postgres` | the Scriptorium: one PostgreSQL 18 pod, its sealed superuser password, its claim on `pg18-infra` and its wall | `storage`: the claim needs its PersistentVolume; `cilium` for its network policy |
| `vaultwarden` | the Reliquary: Vaultwarden, its sealed secrets, its claim, its road and its wall | `postgres` for its database (and through it the volume and Cilium); `traefik` for the gate and the `Middleware` type |
| apps | the reason the realm exists | gates, certificates, volumes and the Scriptorium |

---

## The Rites of Raising

The full ritual, from bare metal to a living realm. The repo is public, so nodes fetch every file straight from `https://raw.githubusercontent.com/lyynxxx/k3s-homelab/main/<path>`; below, `$RAW` stands for that prefix.

**1. Forge the vessels.** Each VM gets two virtio NICs, created with these MACs. The profiles bind each address to its MAC, so the MACs must match:

| VM | NIC1: LAN, `br-ext` | NIC2: storage, `br-strg` |
|---|---|---|
| node1 | `52:54:00:1e:1d:d0` → `192.168.69.20` | `52:54:00:15:15:20` → `10.15.15.20` |
| node2 | `52:54:00:1e:1d:d1` → `192.168.69.21` | `52:54:00:15:15:21` → `10.15.15.21` |
| node3 | `52:54:00:1e:1d:d2` → `192.168.69.22` | `52:54:00:15:15:22` → `10.15.15.22` |

NIC1 must come up as `ens3`: the L2 announcement policy matches that name. Boot each VM's openSUSE Leap 16 installer with `inst.auto=$RAW/bootstrap/1_opensuse/k3s1.jsonnet` (`k3s2`, `k3s3` for the brothers). The profile wipes `/dev/vda` first, so a reinstall over an old disk starts clean.

**2. Light the first flame.** The join token is forged once in the cluster's life, on your workstation with `openssl rand -hex 32`, and kept in your password manager. On node1, copy `bootstrap/2_k3s/config-init.yaml` to `/etc/rancher/k3s/config.yaml`, write the token file, and install the pinned k3s:

```bash
RAW=https://raw.githubusercontent.com/lyynxxx/k3s-homelab/main
mkdir -p /etc/rancher/k3s
curl -sfL $RAW/bootstrap/2_k3s/config-init.yaml -o /etc/rancher/k3s/config.yaml
(umask 077; echo 'THE_TOKEN' > /etc/rancher/k3s/token)
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION='v1.36.4+k3s1' sh -
rpm -q k3s-selinux     # the installer added the SELinux policy
```

`kubectl get nodes` now shows node1 as `NotReady`. Expected: the realm has no veins yet.

**3. Weave the Veins.** On node1, install Cilium with the version and values file (`infrastructure/networking/cilium/release/values.yaml`) from this repo:

```bash
RAW=https://raw.githubusercontent.com/lyynxxx/k3s-homelab/main
curl -sfL $RAW/infrastructure/networking/cilium/release/values.yaml -o values.yaml
helm repo add cilium https://helm.cilium.io/
helm install cilium cilium/cilium \
  --version 1.20.2 \
  --namespace kube-system \
  --kubeconfig /etc/rancher/k3s/k3s.yaml \
  -f values.yaml
```

node1 turns `Ready`.

**4. Call the brothers.** On node2, then node3, **one at a time** (wait for `Ready` before the next: etcd adds one member at a time). The same as step 2, with `config-server.yaml` and the same token. They find the realm through the Rallying Stone and join the ledger. Cilium follows them on its own.

```bash
RAW=https://raw.githubusercontent.com/lyynxxx/k3s-homelab/main
mkdir -p /etc/rancher/k3s
curl -sfL $RAW/bootstrap/2_k3s/config-server.yaml -o /etc/rancher/k3s/config.yaml
(umask 077; echo 'THE_TOKEN' > /etc/rancher/k3s/token)
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION='v1.36.4+k3s1' sh -
```

**5. Hand over the seal.** Give the cluster the age private key **before** Flux arrives, so its very first pass can open the Sealed Scrolls. The key comes from your password manager, never from git. Use **the same key** whose public half is in `.sops.yaml`: every `*.sops.yaml` in the repo is sealed for it. A new key means re-sealing each of them first ([Sealing a Scroll](#sealing-a-scroll)), or Flux can't open them.

```bash
kubectl create namespace flux-system
kubectl -n flux-system create secret generic sops-age \
  --from-file=age.agekey=/dev/stdin    # paste the key file, then Ctrl-D
```

**6. Summon the Inquisitor.** On node1, with the Flux CLI pinned to the version in `clusters/homelab/flux-system/`. Bootstrap asks for a GitHub token with Administration and Contents write access on this repo; it needs that token only once, to register a fresh SSH deploy key, which Flux then uses. Delete the previous cluster's deploy key in the repo settings first, and revoke the token once bootstrap succeeds.

```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# Install the Flux CLI (its installer unpacks a tarball, hence tar)
command -v tar || zypper -n in tar
curl -s https://fluxcd.io/install.sh | FLUX_VERSION=2.10.1 bash
flux --version        # 2.10.1
flux check --pre

# Bootstrap (asks for the GitHub token)
flux bootstrap github --token-auth=false \
  --owner=lyynxxx --repository=k3s-homelab \
  --branch=main --path=clusters/homelab --personal
```

Flux swears in Cilium through the Oath of Fealty, then raises every other circle in order.

**7. Inspect the ranks.**

```bash
flux get kustomizations          # every row Ready
flux get hr -n kube-system cilium   # Ready, and the Cilium pods did not restart
kubectl get svc -n traefik       # EXTERNAL-IP shows .200 and .201
```

---

## The Wisdom of the Elders

The reasons behind each choice, for the day you doubt them.

**Three servers and zero workers.** etcd needs a majority to write anything. Three members make two a majority, so one may fall. Two nodes would serve you worse than one: lose either and the ledger freezes.

**One Weaver instead of three servants.** Cilium alone does what flannel, kube-proxy and MetalLB did in the first campaign: pod networking, Service load balancing in eBPF, and LoadBalancer IPs announced on the LAN through ARP.

**Native routing, no tunnel.** All three nodes share one LAN (`192.168.69.0/24`), so pod traffic can cross between them as plain packets, without wrapping every packet in a VXLAN cloak. Less overhead, and it unlocks the next choice.

**DSR keeps the Messenger's true face.** The IP `.200` lives on one node at a time, whichever node holds the announcement lease. If the Traefik soldier on duty stands on a different node, Cilium must carry the Messenger across. In the default mode (SNAT) it swaps the Messenger's face for its own node's, and Traefik sees `192.168.69.21` instead of the real visitor. An IP allowlist then turns useless, or worse, lets strangers in. With DSR (Direct Server Return), Cilium carries the Messenger unmasked and the soldier answers the Messenger directly. Cilium can't do DSR through a VXLAN tunnel, and its L2 announcements don't support the other usual trick (`externalTrafficPolicy: Local`). Native routing plus DSR is the road that works.

**The Weaver speaks to its own Crown.** Cilium reaches the Kubernetes API at `127.0.0.1:6444`, the local API port k3s opens on every node. Route it through the Rallying Stone on pfSense instead, and a firewall reboot would cripple the network inside the cluster.

**The Charter of Gates instead of Ingress.** Gateway API is the newer Kubernetes standard, and it lets the gate's owner decide who may build roads to it. A namespace must fly the banner `gateway-access: public` (or `admin`) before its HTTPRoutes can attach to the gate.

**One Gatekeeper, two gates.** Traefik runs 2 or 3 soldiers spread across the nodes, behind two Services. `.200` exposes the public entrypoints and nothing else; `.201` exposes the admin entrypoint and nothing else. A Messenger at `.200` can't reach a dashboard even with a forged hostname, because `.200` has no door to the admin entrypoint.

**The Public Gate speaks only HTTPS.** Its plain-HTTP listener accepts routes from Traefik's own namespace alone, and the one route there answers every request with a redirect to HTTPS. Each app gets its own HTTPS listener and certificate: Traefik rejects a whole listener when any certificate on it fails, so a broken certificate darkens one app, never all of them.

**DNS-01 for the Postern.** The Oracle grants a certificate after you prove you own the domain. With HTTP-01 the Oracle visits your site over the internet, and the Postern at `.201` stays unreachable by design. With DNS-01 you prove ownership by writing a TXT record through your DNS provider's API. It works for hidden hosts and wildcards alike.

**Sealed Scrolls in plain sight.** Secrets live in files named `*.sops.yaml`. SOPS encrypts only their `data` and `stringData` fields, so the rest stays readable in diffs. Flux keeps the age private key in the `sops-age` Secret. Every Flux `Kustomization` that carries secrets needs its own `decryption:` block; the root one alone doesn't cover its children.

---

## Sealing a Scroll

How a secret gets into git, with the DigitalOcean token for DNS-01 as the worked example. You need `sops` 3.9 or newer and a clone of this repo. Sealing uses only the public key in `.sops.yaml`; the age private key stays in your password manager.

The DigitalOcean token needs just the `domain` read and write scopes. Its Secret lives in `cert-manager` because ClusterIssuers look up their secrets in that namespace.

**1. Seal it.** From the repo root. The token goes from your keyboard straight into the encrypted file, so the plaintext never touches the disk or your shell history.

```bash
read -rsp 'DigitalOcean token: ' DO_TOKEN; echo
sops encrypt --filename-override infrastructure/cert-manager/issuers/digitalocean-dns.sops.yaml \
  > infrastructure/cert-manager/issuers/digitalocean-dns.sops.yaml <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: digitalocean-dns
  namespace: cert-manager
stringData:
  access-token: "${DO_TOKEN}"
EOF
unset DO_TOKEN
```

sops reads the manifest from stdin. `--filename-override` tells it which `.sops.yaml` rule applies: the name ends in `.sops.yaml`, so `stringData` gets encrypted for the age key listed there.

**2. Check the seal.** The value must read `ENC[AES256_GCM,…]`, and the `recipient` must be the age key from `.sops.yaml`:

```bash
grep -E 'access-token|recipient' infrastructure/cert-manager/issuers/digitalocean-dns.sops.yaml
```

**3. Wire it.** List the file in its folder's `kustomization.yaml`. The Flux `Kustomization` that applies the folder needs a `decryption:` block, as `clusters/homelab/cert-manager-issuers.yaml` has; Flux decrypts with the `sops-age` Secret on the way into the cluster.

**Rotating** is the same rite: seal the new value over the old file, commit, then revoke the old token at the provider. Reading a sealed file back needs the private key: `SOPS_AGE_KEY_FILE=/path/to/age.agekey sops decrypt <file>`.

---

## Carving a Crypt

How an app gets a volume in the Undercroft, with `pg18-infra` as the worked example. Each volume is one ZFS zvol on `hyve00`, exported as its own iSCSI target, plus one PersistentVolume in `infrastructure/storage/`. All volumes share one login: the cluster's initiator name `iqn.2026-05.zfs.over.iscsi:k3s-cluster` and the CHAP user `k3s`, whose password lives in your password manager and, sealed, in `infrastructure/storage/iscsi-chap.sops.yaml`.

`pg18-infra` was carved before this procedure existed, so the first new volume is the first full run of steps 1 and 2. Read the `targetcli ls` output at the end of step 2 carefully.

**1. Carve the zvol.** On `hyve00`, as root. Name it after the app's claim.

```bash
N=pg18-infra
zfs create -V 30G "issd/k3s-iscsi/$N"
```

**2. Export it, locked.** The target admits one initiator name, only with the CHAP login, and only on the storage bridge.

```bash
T=/iscsi/iqn.2026-05.zfs.over.iscsi:k3s.$N/tpg1
I=iqn.2026-05.zfs.over.iscsi:k3s-cluster

targetcli set global auto_add_default_portal=false   # once per host: no 0.0.0.0 portal on new targets
targetcli /backstores/block create name="$N" dev="/dev/zvol/issd/k3s-iscsi/$N"
targetcli /iscsi create "iqn.2026-05.zfs.over.iscsi:k3s.$N"
targetcli "$T/luns" create "/backstores/block/$N"
targetcli "$T/portals" create 10.15.15.1 3260
targetcli "$T/acls" create "$I"                       # maps lun0 to the cluster's initiator
targetcli "$T/acls/$I" set auth userid=k3s
read -rsp 'CHAP password (k3s): ' CHAP; echo         # paste it from the password manager
targetcli "$T/acls/$I" set auth password="$CHAP"
printf %s "$CHAP" | sha256sum; unset CHAP
targetcli "$T" set attribute generate_node_acls=0 authentication=1
targetcli saveconfig
targetcli ls "$T"
```

The tree must show `no-gen-acls, auth per-acl`, one ACL with `1-way auth, Mapped LUNs: 1`, and the single portal `10.15.15.1:3260`.

**3. Prove the login matches.** From the cluster's side, a wrong CHAP login looks exactly like a broken one: the pod hangs in `ContainerCreating` with `iscsiadm: … (24 - iSCSI login failed due to authorization failure)`. Check both halves before any pod tries:

```bash
targetcli "$T/acls/$I" get auth userid  # on hyve00: userid=k3s
kubectl -n kube-system get secret iscsi-chap \
  -o jsonpath='{.data.node\.session\.auth\.password}' | base64 -d | sha256sum   # on node1: same hash as step 2
```

**4. Raise the PersistentVolume.** Copy `infrastructure/storage/pg18-infra.yaml` to `<name>.yaml`, change the name, size, `iqn` and `claimRef`, and list the file in that folder's `kustomization.yaml`. The app's claim pairs with it like this:

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pg18-infra
  namespace: postgres
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: ""        # matches the PV, and keeps k3s's local-path class away
  volumeName: pg18-infra
  resources:
    requests:
      storage: 30Gi
```

After the push, `kubectl get pv <name>` shows `Available`, then `Bound` once the claim exists. On first mount kubelet formats the zvol as xfs, but only if the device is blank. A filesystem that is already there gets mounted as it is, old files and all.

A zvol fresh from step 1 is all zeros. Don't trust that a reused one is blank, even when `wipefs <device>` on `hyve00` says so: `pg18-infra` passed that check and still held an old xfs with a whole PostgreSQL cluster on it. Before the app's first start, look inside from a throwaway pod. While the app is down, the same pod can clear it (`rm -rf /data/*`):

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: peek
  namespace: postgres          # the claim's namespace
spec:
  restartPolicy: Never
  containers:
    - name: peek
      image: docker.io/library/busybox:1.37
      command: [ls, -la, /data]
      volumeMounts: [{name: data, mountPath: /data}]
  volumes:
    - name: data
      persistentVolumeClaim: {claimName: pg18-infra}
EOF
kubectl -n postgres wait --for=jsonpath='{.status.phase}'=Succeeded pod/peek --timeout=180s
kubectl -n postgres logs peek; kubectl -n postgres delete pod peek
```

**A Released volume.** Deleting the claim, or the app's whole namespace, leaves the data on the zvol and the PV `Released`. A new claim with the same name won't bind until the PV forgets the old one. This rite hasn't been tested here yet:

```bash
kubectl patch pv <name> --type json -p '[{"op":"remove","path":"/spec/claimRef/uid"}]'
```

---

## Opening a Ledger

How an app gets its own database and role in the Scriptorium. Each app writes only to its own database, under its own role, and no other role may even connect to it. Done once in the life of the database: both live on `pg18-infra`, so they survive a rebuild of the realm.

The rite lives beside the Scriptorium, every step explained: [`apps/postgres/README.md`](apps/postgres/README.md), *A new app: database and role*. In short, on node1: forge a hex password, create the role and the database, close the database to every other role, then set the password with psql's `\password`. Never inside SQL: a failed `CREATE ROLE … PASSWORD` lands in the server log, password and all.

The app reaches it as `postgresql://<app>:<password>@postgres.postgres.svc:5432/<app>`, from a namespace labelled `postgres-access: "true"` ([Walls Between the Halls](#walls-between-the-halls)). That URL is a secret: seal it ([Sealing a Scroll](#sealing-a-scroll)).

---

## Founding a Hall

How a new app comes to live behind the Public Gate with its own database: a checklist, with Vaultwarden as the template. Copy its files and change the names. Below, `<app>` names everything the app owns (namespace, database, role, volume, Flux layer) and `<host>` is its hostname under `angelhost.eu`. [Raising Vaultwarden](#raising-vaultwarden) shows every step with real values.

**By hand, before git:**

1. *A volume*, only if the app keeps files of its own: [Carving a Crypt](#carving-a-crypt) with `N=<app>`.
2. *A ledger*: [Opening a Ledger](#opening-a-ledger) with `APP=<app>`.
3. *A name*: an A record for `<host>` at DigitalOcean, and a pfSense DNS host override `<host> → 192.168.69.200`.
4. *Sealed secrets*: like step 4 of Raising Vaultwarden. At least `database-url`; an app that wants host, port, user and password as separate settings gets the four as plain settings, and only the password goes into the sealed file.

**In git, one branch:**

| File | Start from | Change |
|---|---|---|
| `infrastructure/storage/<app>.yaml`, listed in that folder's `kustomization.yaml` | `vaultwarden.yaml` | name, size, `iqn`, `claimRef` (skip without a volume) |
| `infrastructure/ingress/traefik/public-gateway.yaml` | the `vault` listener | a new listener: name, `hostname`, `certificateRefs` |
| `infrastructure/ingress/traefik/config/certificates.yaml` | `vault-angelhost-eu` | a new Certificate: name, `secretName`, `dnsNames`; issuer `letsencrypt-staging` |
| `apps/<app>/namespace.yaml` | Vaultwarden's | the name; keep both banners |
| `apps/<app>/<app>.sops.yaml` | step 4 above | sealed, never plain |
| `apps/<app>/pvc.yaml`, `service.yaml` | Vaultwarden's | names, port |
| `apps/<app>/statefulset.yaml` | Vaultwarden's | pinned image, settings, port, health checks, user; one pod with a volume is a StatefulSet, without one a Deployment will do |
| `apps/<app>/httproute.yaml` | Vaultwarden's | `sectionName` (the new listener), hostname; drop the `/admin` rule and `admin-allowlist.yaml` if the app has no admin page |
| `apps/<app>/network-policy.yaml` | Vaultwarden's | the app's port; keep PostgreSQL; internet only as named hosts, like `infrastructure/cert-manager/controller/network-policy.yaml` (Vaultwarden's open 80/443 exists only for website icons) |
| `apps/<app>/kustomization.yaml` | Vaultwarden's | the file list |
| `clusters/homelab/<app>.yaml`, listed in `clusters/homelab/kustomization.yaml` | `vaultwarden.yaml` | name, path; keep `dependsOn` postgres and traefik, and the `decryption` block |

**Check before the push**, on buildvm. The build must succeed, every object must be valid (the sealed Secret's `sops` field is the one expected complaint), and gitleaks must find nothing:

```bash
mise exec kustomize@5 -- kustomize build apps/<app> \
  | podman run --rm -i ghcr.io/yannh/kubeconform:latest -strict -summary -schema-location default \
      -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' -
git add -A && gitleaks git --staged
```

**After the push:** the checks of step 6 in Raising Vaultwarden with the new names, then the production certificate (step 7). An app that can't reach something is usually a missing door: [Watching the walls](#watching-the-walls) shows what its wall dropped.

---

## Raising Vaultwarden

The Reliquary: [Vaultwarden](https://github.com/dani-garcia/vaultwarden), a server for the Bitwarden apps, at `https://vault.angelhost.eu`. The vault is encrypted on your devices with your master password, so the server only ever holds ciphertext: in its own database in the Scriptorium, plus attachments, Sends, the icon cache and the key that signs logins on its own `vaultwarden` volume. [Founding a Hall](#founding-a-hall) turns these steps into the pattern for any app.

> *Plain words:* the Public Gate (`.200`) serves Vaultwarden over HTTPS on its own listener and certificate. Signups are closed: accounts come by invitation from the admin page, which answers only the VPN. Its walls let in Traefik alone, and let it out to its database and to the public internet on 80/443, for website icons and Bitwarden's EU push relay.

**Who sees what.** Vaultwarden fetches website icons itself and keeps them for 30 days, so no icon service learns which sites your vault holds; each site sees one request from your home IP. The push relay wakes your phones when the vault changes. It sees random IDs, the kind of change and when, never names, sites or passwords (checked in Vaultwarden's source).

**1. Carve its crypt.** [Carving a Crypt](#carving-a-crypt), steps 1 to 3, with `N=vaultwarden` and `zfs create -V 10G`. The PersistentVolume and the claim are already in git.

**2. Open its ledger.** [Opening a Ledger](#opening-a-ledger), with `APP=vaultwarden`.

**3. Gather the secrets.**

- *The database password* from step 2.
- *The admin token.* Pick an admin password and keep it in your password manager, then hash it. The cluster only ever sees the hash:

  ```bash
  podman run --rm -it docker.io/vaultwarden/server:1.37.5 /vaultwarden hash
  ```

- *The push relay's ID and key.* At [bitwarden.com/host](https://bitwarden.com/host), pick the data region **European Union**, give an email, and copy the Installation ID and Key.

**4. Seal them.** From the repo root, with `sops` (`mise exec sops@3 -- sops …` on buildvm). Nothing touches the disk unsealed. The parentheses make bash read the whole block before it asks anything, so a pasted line can't land in a prompt, and the answers vanish when the block ends:

```bash
(
read -rsp 'Database password: ' DB_PW; echo
read -rsp 'Admin token hash ($argon2id$...): ' ADMIN_HASH; echo
ADMIN_HASH=${ADMIN_HASH#ADMIN_TOKEN=}; ADMIN_HASH=${ADMIN_HASH//\'/}   # accept the line as `hash` prints it
read -rp  'Push installation ID: ' PUSH_ID
read -rsp 'Push installation key: ' PUSH_KEY; echo
sops encrypt --filename-override apps/vaultwarden/vaultwarden.sops.yaml \
  > apps/vaultwarden/vaultwarden.sops.yaml <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: vaultwarden
  namespace: vaultwarden
stringData:
  database-url: "postgresql://vaultwarden:${DB_PW}@postgres.postgres.svc:5432/vaultwarden"
  admin-token: '${ADMIN_HASH}'
  push-installation-id: "${PUSH_ID}"
  push-installation-key: "${PUSH_KEY}"
EOF
)
grep -E 'database-url|admin-token|push-installation|recipient' apps/vaultwarden/vaultwarden.sops.yaml
```

Every value must read `ENC[AES256_GCM,…]`.

**5. Point the name at the gate.** `vault.angelhost.eu` needs an A record at DigitalOcean for your public IP, which pfSense forwards to `.200`. Inside, give pfSense's DNS resolver a host override `vault.angelhost.eu → 192.168.69.200`: LAN and VPN clients then reach the gate directly, and the admin page sees a VPN client's real `192.168.113.x` address instead of pfSense's.

**6. Raise it.** Push. The certificate comes from `letsencrypt-staging` first ([Law 4](#the-laws-of-the-realm)), so browsers distrust it for now:

```bash
flux get kustomizations traefik-config vaultwarden        # both Ready
kubectl -n traefik get certificate vault-angelhost-eu     # READY True
kubectl -n vaultwarden get pods,pvc                       # Running, Bound
curl -sI http://vault.angelhost.eu/ | head -3             # 301 to https://vault.angelhost.eu/
curl -sk https://vault.angelhost.eu/alive                 # a timestamp
```

**7. The real certificate.** In `infrastructure/ingress/traefik/config/certificates.yaml`, switch the issuer to `letsencrypt-production` and push. cert-manager replaces the certificate within minutes; a browser now trusts `https://vault.angelhost.eu`.

**8. The first account.** From the VPN, open `https://vault.angelhost.eu/admin`, log in with the admin password, and invite your email under *Users*. Then create the account with that email at `https://vault.angelhost.eu`. In every Bitwarden app, choose *self-hosted* and enter the same URL. From outside the VPN, `/admin` answers 403.

Settings belong in `apps/vaultwarden/statefulset.yaml`. The admin page can save settings too, but those land in `/data/config.json` and quietly override git.

**After a rebuild of the realm**, none of this is needed: the volume and the ledger live on `hyve00`, the sealed secrets in git, and Flux raises Vaultwarden again as it is. Steps 1 to 5 are for a Vaultwarden from nothing. Losing only the `vaultwarden` volume costs the attachments, the Sends and the login key, so every device logs in again; the vault itself is in the ledger.

---

## Walls Between the Halls

Every hall of the realm stands sealed. A pod wakes behind four walls: it may ask CoreDNS for a name, and nothing more. It hears no one, calls no one, and can't see the halls beside it, its own hall included. Every door through a wall is carved on purpose, and the carving sits beside the manifests of the pod it serves.

> *Plain words:* Cilium network policies with default deny. `infrastructure/networking/policies/default-deny.yaml`, a cluster-wide policy, drops all traffic to and from every pod in every namespace (traffic within a namespace too), except DNS lookups at CoreDNS. Each component then allows exactly the flows it needs in its own `network-policy.yaml`. Every policy here only adds allowances, so a wall opens only where a policy names the traffic.

The doors carved so far:

| Pod | Who may call it | Whom it may call |
|---|---|---|
| every pod | nobody | CoreDNS on port 53 |
| CoreDNS | every pod, port 53 | pfSense `:53`, the API server |
| metrics-server | the API server, `:10250` | the API server, the kubelets `:10250` |
| local-path-provisioner | nobody | the API server |
| Flux source-controller | kustomize- and helm-controller, `:9090` | the API server, notification-controller, `github.com:22`, the chart hosts `:443` |
| Flux kustomize- and helm-controller | nobody | the API server, source-controller, notification-controller |
| Flux notification-controller | the other Flux controllers, `:9090` | the API server |
| Traefik | the world on `:8000` and `:8443`; the VPN alone on `:8001` | the API server, pods in namespaces flying a `gateway-access` banner |
| cert-manager (every part) | the webhook: the API server, `:10250` | the API server; the controller also Let's Encrypt and DigitalOcean's API `:443` and DigitalOcean's nameservers `:53` |
| PostgreSQL | pods in namespaces labelled `postgres-access: "true"`, `:5432` | nobody |
| Vaultwarden | Traefik, `:8080` | PostgreSQL `:5432`; the public internet on `:80` and `:443` (website icons, the EU push relay), never a private address |

No pod reaches the nodes (SSH, kubelet, etcd), the LAN, `hyve00`, the storage network or pfSense, unless the table says so. Two things stand outside the walls: Cilium itself, which runs on the host network, and each node's view of its own pods, which Cilium always allows so that kubelet's health probes work. One crack remains: every pod can ask CoreDNS about any name, so it can learn which Services exist, though it can't reach them.

**Named hosts, not the open internet.** The two pods that leave the realm, source-controller and the cert-manager controller, reach only hostnames listed in their policies. Their DNS lookups pass through Cilium's DNS proxy, which learns the addresses behind the listed names and opens only those. A new `HelmRepository` or `OCIRepository` needs its host added to `infrastructure/networking/policies/flux-system.yaml` in the same commit, or source-controller can't fetch it.

### Walling in an app

1. **Banners on the namespace.** `gateway-access: public` (or `admin`) lets the app's routes attach to the gate and lets Traefik's traffic out toward it. `postgres-access: "true"` opens the Scriptorium's door to it.
2. **Its own `network-policy.yaml`**, listed in the app's `kustomization.yaml`. The Scriptorium only opens its side of the door. The app opens its own side, and only Traefik, on the app's own port, gets in:

   ```yaml
   apiVersion: cilium.io/v2
   kind: CiliumNetworkPolicy
   metadata:
     name: <app>
     namespace: <app>
   spec:
     endpointSelector:
       matchLabels:
         app.kubernetes.io/name: <app>
     ingress:
       - fromEndpoints:
           - matchLabels:
               k8s:io.kubernetes.pod.namespace: traefik
               app.kubernetes.io/name: traefik
         toPorts:
           - ports:
               - port: "<the app's container port>"
                 protocol: TCP
     egress:
       - toEndpoints:
           - matchLabels:
               k8s:io.kubernetes.pod.namespace: postgres
               app.kubernetes.io/name: postgres
         toPorts:
           - ports:
               - port: "5432"
                 protocol: TCP
   ```

   An app that must reach the internet lists the hostnames, as `infrastructure/cert-manager/controller/network-policy.yaml` does: a DNS rule through the proxy, then `toFQDNs`.
3. **Its Flux Kustomization waits for `cilium`**, directly or through `postgres`: the policy is a Cilium type.

### Watching the walls

Cilium's built-in Hubble sees every flow on its own node. Ask all three nodes what the walls stopped:

```bash
for p in $(kubectl -n kube-system get pods -l k8s-app=cilium -o name); do
  echo "== $p"
  kubectl -n kube-system exec "$p" -c cilium-agent -- hubble observe --verdict DROPPED --last 200 -o compact
done
```

**The dry run.** With `policyAuditMode: true` in the Weaver's values, Cilium drops nothing and marks each flow a policy would drop with the verdict `AUDIT` instead (`--verdict AUDIT` above). New walls go up this way: first the dry run, then enforcement once the `AUDIT` log stays clean. Use it again before a large change to the walls, then set it back to `false`.

### When the walls lock out Flux

If a policy blocks source-controller, Flux can't fetch the fix from git. Open flux-system by hand on node1, push the fix, then let Flux raise the walls again:

```bash
flux suspend kustomization network-policies      # or the layer that carries the broken policy
kubectl delete ciliumclusterwidenetworkpolicy default-deny
kubectl -n flux-system delete ciliumnetworkpolicy --all
# push the fix to git, then:
flux resume kustomization network-policies
```

With no policy selecting them, Flux's pods run unwalled until the resume. Without the suspend, Flux puts the broken policy back within ten minutes.

---

## The Laws of the Realm

1. **Change the realm through git.** `kubectl edit` is heresy, and Flux reverts it within ten minutes.
2. **Pin every version.** Charts, CRDs, k3s, Cilium. A relic of unknown age brings unknown curses.
3. **Seal before you commit.** A plaintext secret that touched git counts as burned. Rotate it.
4. **Ask the staging Oracle first.** Let's Encrypt production enforces rate limits, and a broken issuer can lock you out for hours or days. Prove the road works against `letsencrypt-staging`, then switch.
5. **`cluster-init` happens once.** Every rebuild, node1 included, uses `config-server.yaml`.
6. **Never remove the Weaver's HelmRelease.** Remove Cilium and you remove the floor Flux stands on.
7. **Gate listeners use Traefik's inner ports.** A `Gateway` listener names the port Traefik listens on inside its pod: `8000` for web, `8443` for websecure, `8001` for admin. Traefik matches listener to entrypoint by that number. Write 80 or 443 and the listener matches nothing.
8. **Every pod is walled in.** A new app brings its own `network-policy.yaml` that names every flow it needs, and nothing more ([Walls Between the Halls](#walls-between-the-halls)). A new chart host goes into Flux's allowlist in the same commit.

---

## The Chronicle So Far

Deeds done:

- [x] Three nodes forged from the Agama profiles
- [x] k3s `v1.36.4+k3s1` with embedded etcd on all three nodes
- [x] Cilium `1.20.2` with the IP pool `.200` to `.219` and L2 announcements
- [x] Cilium rewoven: native routing, DSR (a test Service saw the real client IP on every request), API at `127.0.0.1:6444`
- [x] The Oath of Fealty: Flux's HelmRelease adopted the hand-installed Cilium without a restart (values in `infrastructure/networking/cilium/release/`)
- [x] `cilium-config` has its own Flux Kustomization, and Traefik waits for it
- [x] Flux `v2.10.1` bootstrapped, with SOPS + age wired into the root Kustomization
- [x] Gateway API `v1.6.1` CRDs
- [x] Traefik with the public Gateway (HTTP only for now)
- [x] cert-manager `v1.21.2` with Let's Encrypt staging and production issuers, DNS-01 through DigitalOcean with the token sealed by SOPS (a staging certificate issued in under two minutes)
- [x] Traefik: 2 replicas on separate nodes; the admin gate on `.201` serves admin routes with the client's real IP, and `.200` answers them with 404
- [x] The Postern's inner guard: a VPN-only IP allowlist on the admin entrypoint (VPN gets through, anything else gets 403)
- [x] The k3s scrolls as real files: `config-init.yaml` and `config-server.yaml`
- [x] The Agama profiles and the L2 announcement policy agree on the network interface name (`ens3`)
- [x] **The Trial by Fire:** all three nodes wiped and the realm raised again from this book alone. Flux brought every layer back Ready; the gates, DSR and the allowlist passed again; each node came up with its storage NIC on `10.15.15.0/24` and `iscsid` running
- [x] The Undercroft: `pg18-infra`, a 30G zvol on `hyve00` over iSCSI (storage bridge only, one initiator name, CHAP), written on node1 and read back on node2
- [x] The Scriptorium: PostgreSQL `18.7` on `pg18-infra`, running as uid 999 without capabilities, with a sealed superuser password and `scram-sha-256` on every TCP connection, port-forward included

Deeds ahead:

- [x] The Walls Between the Halls: default deny for every pod. First a dry run in audit mode: every walled pod reconnected under a recording of all policy verdicts, and nothing would have been dropped. Then enforced: a scratch pod resolves names and reaches nothing else (PostgreSQL, the API server, a node's SSH, kubelet and etcd, the iSCSI portal, pfSense, the internet), while Flux fetches through its named hosts and cert-manager issues a staging certificate for a fresh name through DigitalOcean
- [x] An HTTPS listener on the Public Gate (`vault.angelhost.eu`), plain HTTP redirect-only, with a Let's Encrypt production certificate through DNS-01 (DigitalOcean took 20 minutes to publish the challenge record; cert-manager waited it out)
- [x] The Reliquary: Vaultwarden `1.37.5` behind the Public Gate, on its own 10G volume, reached from the internet through pfSense's port forward and from inside through its host override; its admin page VPN-only
- [ ] A backup of the Scriptorium, before real passwords move into the Reliquary

---

## Relics and Their Ages

| Relic | Version | Pinned in |
|---|---|---|
| openSUSE Leap | 16 | `bootstrap/1_opensuse/` |
| k3s | `v1.36.4+k3s1` | `bootstrap/2_k3s/` |
| Cilium | `1.20.2` | `infrastructure/networking/cilium/release/helmrelease.yaml` and Rites step 3 |
| Flux | `v2.10.1` | `clusters/homelab/flux-system/gotk-components.yaml` |
| Gateway API | `v1.6.1` | `infrastructure/gateway-api/` |
| Traefik chart | `41.6.0` | `infrastructure/ingress/traefik/helmrelease.yaml` |
| cert-manager | `v1.21.2` | `infrastructure/cert-manager/controller/repository.yaml` |
| PostgreSQL | `18.7` (image `postgres:18.7-trixie`) | `apps/postgres/statefulset.yaml` |
| Vaultwarden | `1.37.5` (image `vaultwarden/server:1.37.5`) | `apps/vaultwarden/statefulset.yaml` |

---

## The Map of the Archives

```
.
├── bootstrap/                Circle 0: done by hand, in order
│   ├── 1_opensuse/           Agama profiles that forge the three nodes
│   └── 2_k3s/                the Crown's scrolls (k3s config)
├── clusters/homelab/         the Inquisitor's throne: where Flux starts reading
│   └── flux-system/          Flux's own components and the SOPS wiring
├── infrastructure/           Circles 1 and 2, one folder per servant
│   ├── networking/cilium/    IP pool and L2 policy; release/ holds the Weaver's values and HelmRelease
│   ├── networking/policies/  the walls: default deny for every pod, kube-system's and flux-system's doors
│   ├── gateway-api/
│   ├── ingress/traefik/
│   ├── cert-manager/
│   └── storage/              the Undercroft: one PersistentVolume per zvol, plus the sealed CHAP login
├── apps/                     what the realm is for, one folder per app
│   ├── postgres/             the Scriptorium: the shared PostgreSQL 18 StatefulSet; its README adds an app's database
│   └── vaultwarden/          the Reliquary: Vaultwarden, its road from the Public Gate and its wall
├── archive/                  the first campaign, kept for reference only
└── .sops.yaml                which files get sealed, and with which key
```

---

## Lexicon for the Uninitiated

**Node.** One machine in the cluster. Here: one of the three VMs.

**Pod.** The smallest thing Kubernetes runs: one or more containers sharing a network address.

**Control plane.** The cluster's brain: the API server, the scheduler, and the database. Here every node carries a full copy.

**etcd and quorum.** etcd is the database where Kubernetes stores everything. Quorum means a majority of members must agree before a write counts. 3 members need 2.

**CNI.** Container Network Interface: the plugin that gives pods their addresses and connects them. Here: Cilium.

**kube-proxy.** The standard component that makes Service IPs work. Cilium replaces it with eBPF programs in the kernel.

**Service and LoadBalancer IP.** A Service gives a group of pods one stable address. A `LoadBalancer` Service also gets an IP on your LAN (`.200`, `.201`) that outsiders can reach.

**L2 announcement and ARP.** ARP is how devices on a LAN ask "who has IP X?". Cilium answers for `.200` from one node, so traffic for that IP lands on that node.

**SNAT and DSR.** Two ways to forward traffic to a pod on another node. SNAT replaces the sender's address with the node's, so the pod loses track of who called. DSR (Direct Server Return) keeps the original sender's address, and the pod replies to the sender directly.

**GitOps.** Keep the desired state of the system in git, and let a controller (Flux) make the real system match it.

**Helm chart and HelmRelease.** A Helm chart packages an application for Kubernetes. A `HelmRelease` is a Flux object that says "install this chart, this version, with these values".

**Two kinds of Kustomization.** They share a name and nothing else. `kustomize.config.k8s.io/Kustomization` (a file named `kustomization.yaml`) lists which manifests belong together. `kustomize.toolkit.fluxcd.io/Kustomization` orders Flux to apply a folder from git, with dependencies and health checks.

**CRD.** Custom Resource Definition: teaches Kubernetes a new object type, such as `Gateway` or `ClusterIssuer`.

**Gateway and HTTPRoute.** A `Gateway` is an entry point with listeners (port + protocol). An `HTTPRoute` is a rule that says "requests for this hostname and path go to this Service".

**ACME, HTTP-01 and DNS-01.** ACME is the protocol Let's Encrypt speaks. HTTP-01 proves domain ownership by serving a file over HTTP. DNS-01 proves it by creating a TXT record in DNS.

**Network policy.** A firewall rule for pods. Here every pod starts with all traffic blocked, and each policy allows one kind of traffic: from whom, to whom, on which port. Cilium enforces them in the kernel.

**SOPS and age.** age is a small, modern encryption tool. SOPS uses it to encrypt selected fields of YAML files, so secrets can sit in git without revealing anything.

---

*May your pods stay Running, your ledger keep quorum, and your certificates renew before the Oracle forgets your name.*
