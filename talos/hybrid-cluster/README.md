# hybrid-cluster

This repository holds the Talos Linux machine configuration for hybrid-cluster.
Talos Linux is the operating system of every node. Kubernetes runs on top of it.
Talstomize turns the files in this directory into one complete configuration
per node, and then sends that configuration to the node with `talosctl`.

The cluster has five nodes. One is a cloud virtual machine that acts as the
control plane. Four are home machines that act as workers. All traffic between
them runs over a WireGuard mesh (an encrypted peer-to-peer network) on addresses
10.10.0.0/24. The home workers share their internet connection through a
wstunnel relay (a TCP-over-WebSocket tunnel tool) hosted by the control plane.

## Nodes

| Name | IP | Role | Purpose |
| --- | --- | --- | --- |
| controlplane-vm-h1 | 10.10.0.1 | controlplane | Hetzner VM. Runs the wstunnel server that relays traffic to the home workers. |
| talos-nd6-u72 | 10.10.0.2 | worker | Zone A. Storage and relay node. Runs the wstunnel ingress server on port 47821. |
| talos-y10-wp0 | 10.10.0.3 | worker | Zone B. Rotational storage. |
| talos-u4x-fce | 10.10.0.4 | worker | Zone C. Rotational storage. |
| talos-upw-y8i | 10.10.1.2 | worker | GPU / AI node. NVIDIA drivers and a power limiter for two RTX 3090 cards. |

KubeSpan provides failover paths between these nodes if the WireGuard mesh
loses a peer. It needs cluster discovery enabled, so do not delete the
generated DiscoveryServiceConfig document.

## Directory layout

- `talstomize.yaml` - the single entry point. It lists the nodes, the cluster
  versions, the installer schematics, and which patches apply to whom.
- `patches/cluster/` - patches that apply to every node.
- `patches/controlplane/` - patches that apply to the control plane only.
- `patches/worker/` - patches that apply to every worker.
- `patches/node/<hostname>/` - patches that apply to one node only.
- `secrets.yaml` - the cluster certificate bundle. See Secrets below.
- `.env` - local secret values, never committed. See Secrets below.

## How a node configuration is built

Talstomize starts from a generated base configuration and merges patches on
top of it. For each node, the order is fixed:

1. An implicit hostname patch.
2. An implicit installer image patch, built from the node's schematic.
3. Cluster-wide patches, in list order.
4. Control-plane or worker patches, in list order.
5. The node's own patches, in list order.

A later patch wins over an earlier one when both set the same field. Patches
merge into existing documents. They do not replace whole documents unless they
carry `$patch: delete`.

Three rules keep merges working. Break one and the failure shows up at apply
time, not at build time.

1. Merges replace lists instead of extending them. A patch that sets
   `nameservers` must contain the complete list you want, not only the new
   address.
2. Never restate a value that the base configuration already provides in the
   same document. Duplicate entries once made kube-apiserver reject its
   PodSecurity admission plugin at startup. Put only your overrides in a
   patch.
3. The `${VAR}` substitution runs before YAML parsing and it looks at comments
   too. Every `${WORD}` in a comment must name a variable that exists, or the
   build fails.

## Installers and schematics

A schematic is a named recipe of kernel arguments and system extensions. The
Image Factory (factory.talos.dev) builds an installer image for every
schematic and every Talos version combination. Each node carries its schematic
in `talstomize.yaml` under `installer.schematic`, and talstomize resolves it
to an image URL automatically. When you raise `talosVersion`, every installer
image follows. You do not pin image URLs in patches anymore.

Two limits matter here. Each node declares its install settings in exactly one
form: either the legacy `machine.install` block or an `UnattendedInstallConfig`
document, never both. And talstomize generates plain `metal-installer` image
URLs only. It cannot generate the `metal-installer-secureboot` variant, so a
reinstall pulls the non-secureboot image.

## Secrets

The repository contains three kinds of secrets, and you must never commit
any of them in plaintext.

- `secrets.yaml` holds the cluster certificate bundle: certificate
  authorities, keys, tokens, and the encryption identity. It is encrypted
  with sops (age recipient). Talstomize decrypts it automatically when the
  `sops` program is on PATH.
- The per-node `wireguard.yaml` files hold WireGuard private keys and
  preshared keys. These are sops-encrypted too. Public keys stay readable on
  purpose.
- The wstunnel tokens live in `.env`, which `.gitignore` excludes. Copy
  `.env.example` to `.env` and fill in the real values. Talstomize loads
  `.env` next to `talstomize.yaml` and substitutes the values into the
  patches at build time. A missing variable stops the build.

To encrypt a file after changing it, run `sops --encrypt --in-place <file>`.
If the file is already encrypted, open it with `sops <file>` and save. Make
sure that your age key is available when you run talstomize, through
`SOPS_AGE_KEY_FILE` or your default key location.

## Commands

Build renders every node configuration into `_out/` and validates it:

```sh
talstomize build
```

Show the changes talstomize will make on the live cluster, without touching
anything:

```sh
talstomize diff
```

Apply one node at a time. Start with a worker, then finish with the control
plane:

```sh
talstomize apply --node talos-nd6-u72
```

Read the diff output before every apply. Expected drift lives in this file's
history, but unexpected drift means stop and read first.