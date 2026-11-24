# IBM Storage Fusion — Ansible Playbook

> **Disclaimer:** this repository is intended for **proofs of concept (PoC) and demos only**, not for production. Its content was developed with the help of an AI assistant. Although it has been tested, it is provided "as is", without warranty of any kind, and all liability is disclaimed. Review it and test it on a non-production cluster before using it.

Ansible playbook to install **IBM Storage Fusion** on an OpenShift cluster, with optional add-ons: Fusion Data Foundation (FDF), Backup & Restore, MetalLB, OpenShift Virtualization, MultiCluster Engine (MCE) and Fusion Access for SAN (iSCSI).

It is idempotent: you can run it again at any time, existing resources are skipped.

---

## 🚀 Quick start

### 1. Prerequisites

- Ansible 2.14+ and the `oc` CLI available in your `PATH`
- Access to the target OpenShift cluster (admin rights)
- An IBM entitlement key: <https://myibm.ibm.com/products-services/containerlibrary>

```bash
ansible-galaxy collection install -r requirements.yml
```

### 2. Configure your cluster

```bash
cp inventory/host_vars/ocp_cluster.yml.example inventory/host_vars/ocp_cluster.yml
```

Edit `inventory/host_vars/ocp_cluster.yml` (this file is gitignored):

| Variable | What to put |
|---|---|
| `ocp_api_url` | `https://api.<cluster>.<domain>:6443` |
| `ocp_username` / `ocp_password` | Cluster admin login **or** |
| `ocp_kubeconfig` | Path to a kubeconfig file (use one of the two, not both) |
| `ocp_entitlement_key` | Your IBM entitlement key |

> Do not want secrets in a file? Pass them on the command line instead (`-e ocp_password=...`) or keep them in a `secrets.yml` file (gitignored) and add `-e @secrets.yml`.

### 3. Run

```bash
ansible-playbook site.yml
```

By default this installs the prerequisites, the Fusion operator and Fusion Data Foundation.

> The first run updates the cluster global pull secret, which makes OpenShift restart its nodes one by one. This is expected.

---

## 🎛️ Choose what to install

Set these flags in `ocp_cluster.yml` or on the command line with `-e`:

| Flag | Default | Installs |
|---|---|---|
| `deploy_prerequisites` | `true` | Pull secret (`cp.icr.io`) and IBM catalog |
| `deploy_fusion_operator` | `true` | Fusion operator and license |
| `deploy_fusion_data_foundation` | `true` | Fusion Data Foundation (Ceph storage) |
| `deploy_fusion_backup` | `false` | Backup & Restore |
| `deploy_metallb` | `false` | MetalLB load balancer |
| `deploy_openshift_virtualization` | `false` | OpenShift Virtualization (KubeVirt) |
| `deploy_multicluster_engine` | `false` | MultiCluster Engine (Hosted Control Planes) |
| `deploy_hcp_lvm_config` | `false` | LVM config for Hosted Control Planes |
| `deploy_kmm` | `false` | Kernel Module Management operator |
| `deploy_fusion_access_san` | `false` | Prepares the environment for Fusion Access for SAN (iSCSI), see below |

**You do not need to enable dependencies yourself.** The playbook turns on what a component needs:

```text
fusion_backup ────────────┐
openshift_virtualization ─┼─► fusion_data_foundation ─► fusion_operator ─► prerequisites
fusion_access_san ────────┘          (+ kmm for fusion_access_san)
multicluster_engine ─► openshift_virtualization + hcp_lvm_config
openshift_virtualization, FDF in provider mode ─► metallb
```

---

## 💡 Examples

```bash
# Default install (prerequisites + Fusion operator + Data Foundation)
ansible-playbook site.yml

# Operator only, without Data Foundation
ansible-playbook site.yml -e deploy_fusion_data_foundation=false

# Add Backup & Restore
ansible-playbook site.yml -e deploy_fusion_backup=true

# Virtualization + MultiCluster Engine
ansible-playbook site.yml -e deploy_openshift_virtualization=true -e deploy_multicluster_engine=true

# Run only one part (tags): prerequisites, fusion_operator, fusion_data_foundation,
# fusion_backup, metallb, kmm, fusion_access_san ...
ansible-playbook site.yml --tags prerequisites
```

---

## 🗄️ Fusion Access for SAN (optional)

> **Important:** `deploy_fusion_access_san` only **prepares the environment**. It does **not install** Fusion Access for SAN itself (operator and its custom resources). Install it afterwards, following the IBM documentation.

It prepares the OpenShift workers and an external **iSCSI target server** so that Fusion Access for SAN can use the LUNs.

**Why Data Foundation (FDF) is required:** Fusion Access for SAN needs a container image registry. The simplest option is the OpenShift internal registry, which needs persistent storage. FDF provides it (CephFS volume), so enabling `deploy_fusion_access_san` also enables FDF, and the playbook backs the internal registry with a CephFS volume (`fdf_configure_registry: true` by default, size set by `fdf_registry_pvc_size`, `100Gi` by default).

1. Prepare the iSCSI server settings:
   ```bash
   cp inventory/host_vars/iscsi_server.yml.example inventory/host_vars/iscsi_server.yml
   ```
   Fill in the SSH access and the LUN sizes. The server must be listed in the `iscsi_servers` group of `inventory/hosts.yml` (already the case by default).
2. In `ocp_cluster.yml`, set `fusion_san_iscsi_server_ip` (see the commented section at the end of the example file).
3. Run:
   ```bash
   ansible-playbook site.yml -e deploy_fusion_access_san=true
   ```

The playbook then installs the prerequisites (Fusion operator, Data Foundation, KMM), configures the workers, creates the iSCSI target and its ACLs, and logs the workers in to the target. Workers reboot during this step (up to 40 minutes).

---

## 📁 Project layout

```text
.
├── site.yml                    # Main playbook (run this)
├── group_vars/                 # Default values
├── inventory/
│   ├── hosts.yml               # Inventory (OpenShift cluster + iSCSI server)
│   └── host_vars/              # Your settings (copy the .example files, gitignored)
├── roles/
│   ├── auth/                   # Login to OpenShift
│   ├── prerequisites/          # Pull secret and IBM catalog
│   ├── fusion_operator/        # Fusion operator and license
│   ├── fusion_data_foundation/ # Data Foundation (Ceph)
│   ├── fusion_backup/          # Backup & Restore
│   ├── metallb/                # MetalLB
│   ├── hcp_lvm_config/         # LVM config for Hosted Control Planes
│   ├── openshift_virtualization/
│   ├── multicluster_engine/
│   ├── kmm/                    # Kernel Module Management
│   ├── fusion_access_san/      # OpenShift side of Fusion Access for SAN
│   └── iscsi_server/           # iSCSI target server side
├── scripts/                    # Helper scripts
└── docs/                       # Procedures and incident write-ups
```
