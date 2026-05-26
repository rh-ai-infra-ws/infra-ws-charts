# module2 — GPU accelerators (NFD + NVIDIA GPU Operator)

Helm chart for **Module 2** of the OpenShift AI infrastructure workshop: install **Node Feature Discovery (NFD)** and the **NVIDIA GPU Operator** on OpenShift, configure **GPU time-slicing** for lab workloads, and optionally run a **post-install Job** that labels GPU nodes so the device plugin picks up the correct sharing profile.

The chart targets OpenShift clusters that use **Operator Lifecycle Manager (OLM)** subscriptions from `openshift-marketplace` and is intended for GitOps (for example Argo CD), including sync-wave ordering on the node-label Job.

## What this chart installs

| Component | Namespace | Source |
|-----------|-----------|--------|
| Node Feature Discovery Operator | `openshift-nfd` | `redhat-operators` / channel `stable` |
| NFD instance (`NodeFeatureDiscovery`) | `openshift-nfd` | Chart template (PCI-focused worker config) |
| NVIDIA GPU Operator (certified) | `nvidia-gpu-operator` | `certified-operators` / channel `v26.3` |
| Time-slicing device plugin `ConfigMap` | `nvidia-gpu-operator` | Chart template |
| `ClusterPolicy` (`gpu-cluster-policy`) | cluster-scoped | Chart template |
| GPU node labeling `Job` (optional) | `nvidia-gpu-operator` | Chart template |

### Install order (conceptual)

```mermaid
flowchart LR
  NFD[NFD Operator + instance]
  GPU[GPU Operator subscription]
  CM[ConfigMap device-plugin-config]
  CP[ClusterPolicy gpu-cluster-policy]
  GFD[GFD labels nvidia.com/gpu.product]
  JOB[Job: nvidia.com/device-plugin.config]
  TS[Time-slicing active on nodes]

  NFD --> GPU
  GPU --> CM
  GPU --> CP
  CP --> GFD
  GFD --> JOB
  JOB --> TS
```

1. **NFD** discovers hardware (including PCI devices) and publishes node labels.
2. **GPU Operator** installs drivers, device plugin, GPU Feature Discovery (GFD), and related daemons.
3. **`device-plugin-config`** defines how many logical `nvidia.com/gpu` resources each physical GPU exposes (time-slicing replicas).
4. **`ClusterPolicy`** wires the device plugin to that `ConfigMap` and enables monitoring components (DCGM, etc.).
5. After GFD sets **`nvidia.com/gpu.product`**, the optional **label Job** sets **`nvidia.com/device-plugin.config`** so nodes use the matching config key (for example `NVIDIA-L4`).

Workshop steps and verification commands are in the **ai50-labs-instruction** repo: `docs/2-accelerators-integration/2-gpu-as-a-service.md` (section *Time-slicing (GPU sharing)*).

## Prerequisites

- OpenShift cluster with access to **Red Hat** and **certified** operator catalogs (`openshift-marketplace`).
- GPU worker nodes (lab examples assume **NVIDIA L4** and product label `NVIDIA-L4`).
- Cluster admin permissions to create namespaces, `Subscription`, `OperatorGroup`, `ClusterPolicy`, and cluster-scoped RBAC for the label Job.
- For the node-label Job: the **`openshift/cli`** image in the internal registry (default in `values.yaml`) and a ServiceAccount that can run `oc` against the API (RBAC included in the chart).

## Chart layout

```
module2/
├── Chart.yaml
├── values.yaml
├── README.md
└── templates/
    ├── nfd/
    │   ├── namespace.yaml
    │   ├── operatorgroup.yaml
    │   ├── operator.yaml          # Subscription
    │   └── nfd.yaml               # NodeFeatureDiscovery CR
    ├── gpu/
    │   ├── namespace.yaml
    │   ├── operatorgroup.yaml
    │   ├── operator.yaml          # Subscription (gpu-operator-certified v26.3)
    │   ├── timerslicing.yaml      # ConfigMap: device-plugin-config
    │   └── time-slicing.json      # ClusterPolicy: gpu-cluster-policy
    └── jobs/
        └── nodel-label.yaml       # SA, ClusterRole(Binding), Job (optional)
```

### Pinned operator versions

| Operator | Channel | Starting CSV (subscription) |
|----------|---------|-----------------------------|
| NFD | `stable` | (OLM resolves latest on channel) |
| GPU Operator (certified) | `v26.3` | `gpu-operator-certified.v26.3.1` |

### Time-slicing defaults

The chart ships a **16-replica** time-slicing profile for **`NVIDIA-L4`**:

- **ConfigMap** `device-plugin-config` — key `NVIDIA-L4` with `sharing.timeSlicing.resources[].replicas: 16`.
- **ClusterPolicy** `gpu-cluster-policy` — `spec.devicePlugin.config.name: device-plugin-config`, GFD enabled, driver `570.172.08`, OCP Driver Toolkit enabled, DCGM exporter with `ServiceMonitor` enabled.

Adjust GPU SKU, replica count, or driver version in the templates (or fork the chart) if your cluster differs.

## Configuration

All tunables are under `nodeLabel` in `values.yaml`:

| Key | Default | Description |
|-----|---------|-------------|
| `nodeLabel.enabled` | `true` | Render ServiceAccount, RBAC, and label Job |
| `nodeLabel.namespace` | `nvidia-gpu-operator` | Namespace for the Job and ServiceAccount |
| `nodeLabel.serviceAccountName` | `gpu-node-label-sa` | Name for SA and ClusterRole(Binding) |
| `nodeLabel.image` | `image-registry.openshift-image-registry.svc:5000/openshift/cli:latest` | Image that provides `oc` |
| `nodeLabel.syncWave` | `"3"` | Argo CD `argocd.argoproj.io/sync-wave` on label resources |
| `nodeLabel.nodeSelector` | `nvidia.com/gpu.product=NVIDIA-L4` | Label selector passed to `oc get nodes -l` (must match GFD **before** time-slicing renames capacity) |
| `nodeLabel.labelKey` | `nvidia.com/device-plugin.config` | Node label key to set |
| `nodeLabel.labelValue` | `NVIDIA-L4` | Must match a key in `device-plugin-config` ConfigMap data |
| `nodeLabel.maxAttempts` | `60` | Poll attempts while waiting for matching nodes |
| `nodeLabel.retryIntervalSeconds` | `30` | Sleep between poll attempts |

Disable the Job if you label nodes manually:

```yaml
nodeLabel:
  enabled: false
```

## Deployment

### Helm

From the repository root:

```bash
helm install module2 ./module2 --namespace nvidia-gpu-operator
```

Helm creates resources in the namespaces defined in the manifests (`openshift-nfd`, `nvidia-gpu-operator`) and cluster-scoped objects (`ClusterPolicy`, ClusterRole for the Job). Use a single release name per environment; upgrading reapplies changed templates.

```bash
helm upgrade module2 ./module2
```

### GitOps (Argo CD)

Apply the chart as an Application source. The node-label resources use **sync wave `3`** so they run after operators and the GPU stack are up and GFD has published `nvidia.com/gpu.product`. Ensure earlier waves (or default sync) install NFD, GPU Operator, `ConfigMap`, and `ClusterPolicy` first.

## Node label Job behavior

When `nodeLabel.enabled` is `true`, Job `job-label-gpu-nodes`:

1. Waits until at least one node matches `nodeLabel.nodeSelector` (default: `nvidia.com/gpu.product=NVIDIA-L4`).
2. Runs `oc label --overwrite node -l <selector> nvidia.com/device-plugin.config=<value>`.
3. Exits with failure if no matching nodes appear within `maxAttempts × retryIntervalSeconds` (default: 30 minutes).

The selector must match the **unsliced** product label from GFD, not the post-time-slicing label suffix (for example `NVIDIA-L4-SHARED`).

## Verification

**Operators and operands**

```bash
oc get pods -n openshift-nfd
oc get pods -n nvidia-gpu-operator
oc get clusterpolicy gpu-cluster-policy
```

**GPU product label (before device-plugin config label)**

```bash
oc get node <NODE_NAME> -o jsonpath='{.metadata.labels}' | jq '.' | grep gpu.product
```

**Time-slicing capacity** (after labeling; lab expects shared product label)

```bash
oc get node --selector=nvidia.com/gpu.product=NVIDIA-L4-SHARED -o json | jq '.items[0].status.capacity'
```

You should see inflated `nvidia.com/gpu` capacity versus physical GPU count (for example 16 replicas × number of GPUs).

## Troubleshooting

| Symptom | Things to check |
|---------|------------------|
| Label Job times out | GPU Operator and GFD not ready; no nodes with `nvidia.com/gpu.product=NVIDIA-L4`; wrong SKU in `values.yaml` |
| Job fails RBAC / `oc` not found | `nodeLabel.image` unreachable; ServiceAccount not bound (chart renders binding when Job enabled) |
| Time-slicing not applied | `ClusterPolicy` `devicePlugin.config.name` not `device-plugin-config`; missing `nvidia.com/device-plugin.config` on nodes; ConfigMap key mismatch |
| OLM install stuck | Catalog sources; `InstallPlan` approval; CSV version vs channel in `templates/gpu/operator.yaml` |

## Maintainers

See `Chart.yaml` for chart version and maintainer contact.
