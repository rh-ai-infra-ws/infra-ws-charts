# module1 — Red Hat OpenShift AI platform

Helm chart for **Module 1** of the OpenShift AI infrastructure workshop: install the **Red Hat OpenShift AI** meta-operator (RHODS), subscribe to **OpenShift Service Mesh 3** (dependency for several AI serving patterns), and apply a **`DataScienceCluster`** profile that turns on the core lab components.

The chart uses **Operator Lifecycle Manager (OLM)** subscriptions from `openshift-marketplace` and is intended for GitOps (for example Argo CD). The `DataScienceCluster` manifest includes Argo CD annotations for sync-wave ordering and dry-run behavior.

## What this chart installs

| Resource | Namespace | Purpose |
|----------|-----------|---------|
| `Namespace` | `redhat-ods-operator` | Target namespace for the OpenShift AI operator |
| `Subscription` (`rhods-operator`) | `redhat-ods-operator` | Installs **Red Hat OpenShift AI** meta-operator |
| `Subscription` (`servicemeshoperator3`) | `openshift-operators` | Installs **OpenShift Service Mesh 3** (cluster-wide operator) |
| `DataScienceCluster` (`default-dsc`) | cluster-scoped | Defines which platform components are **Managed** vs **Removed** |

### Not included in this chart

- **`DSCInitialization` (`default-dsci`)** — Created and reconciled by the OpenShift AI operator after the subscription succeeds. It configures global settings (application namespace, monitoring stack, trusted CA bundle). Verify it in the console or with `oc get dsci`.
- **Component operands** (dashboard pods, pipeline operator, etc.) — Deployed by the meta-operator according to `default-dsc`; they appear in `redhat-ods-applications`, `rhods-notebooks`, and related namespaces.

### Install order (conceptual)

```mermaid
flowchart LR
  SUB[RHODS Subscription]
  MESH[Service Mesh Subscription]
  DSCI[default-dsci Ready]
  DSC[DataScienceCluster default-dsc]
  OPS[Component operands Running]

  SUB --> DSCI
  MESH --> DSC
  DSCI --> DSC
  DSC --> OPS
```

1. OLM installs **rhods-operator** and **servicemeshoperator3** (order between them is not strict; both should succeed).
2. The meta-operator creates **`default-dsci`** and waits until it is **Ready**.
3. **`default-dsc`** (sync wave `2` in GitOps) declares the component profile; the operator reconciles dashboards, workbenches, KServe, pipelines, and other **Managed** services.

Workshop walkthrough: **ai50-labs-instruction** → `docs/1-ocp-ai-operator-components/` (installation, DSC/DSCI, component configuration).

## Prerequisites

- OpenShift cluster with **`redhat-operators`** catalog available.
- **cluster-admin** (or equivalent) to create `Subscription` resources and `DataScienceCluster`.
- Minimum capacity per lab guidance: at least 2 workers, **8 CPUs / 32 GiB RAM** per node, and a default **StorageClass**.
- Functional identity provider for dashboard users (not configured by this chart).

## Chart layout

```
module1/
├── Chart.yaml
├── values.yaml          # not referenced by templates today (see Configuration)
├── README.md
└── templates/
    ├── _helpers.tpl              # grafana-olm helpers (unused by current templates)
    ├── operators/
    │   ├── openshiftai.yaml      # Namespace + RHODS Subscription
    │   └── mesh.yaml             # Service Mesh 3 Subscription
    └── openshiftai/
        └── dsc.yaml              # DataScienceCluster default-dsc
```

### Pinned operator versions

| Operator | Namespace | Channel | Starting CSV |
|----------|-----------|---------|----------------|
| Red Hat OpenShift AI (`rhods-operator`) | `redhat-ods-operator` | `stable-3.3` | `rhods-operator.3.3.2` |
| OpenShift Service Mesh 3 | `openshift-operators` | `stable` | (OLM resolves latest on channel) |

## DataScienceCluster profile (`default-dsc`)

The chart applies a single cluster instance named **`default-dsc`**. Component states:

| Component | State | Notes |
|-----------|--------|--------|
| `dashboard` | Managed | OpenShift AI dashboard |
| `workbenches` | Managed | Namespace `rhods-notebooks` |
| `aipipelines` | Managed | Includes Argo Workflows controllers |
| `kserve` | Managed | `rawDeploymentServiceConfig: Headless`; NIM **Removed** |
| `modelregistry` | Managed | Registry namespace `rhoai-model-registries` |
| `trustyai` | Managed | Eval: `permitCodeExecution` / `permitOnline` **deny** |
| `mlflowoperator` | (empty spec) | Operator default reconciliation |
| `trainer` | (empty spec) | Operator default reconciliation |
| `feastoperator` | Removed | |
| `ray` | Removed | |
| `kueue` | Removed | Default queue names set if enabled later |
| `llamastackoperator` | Removed | |
| `trainingoperator` | Removed | |

**Note:** The initial hands-on lab YAML sometimes enables fewer components (for example **model registry Removed** until a later exercise). This chart’s GitOps baseline is **richer** than that first lab paste—adjust `templates/openshiftai/dsc.yaml` if you need an exact match to a specific lab step.

### GitOps annotations on the DSC

- `argocd.argoproj.io/sync-wave: "2"` — Apply after operator install / `default-dsci` is ready.
- `argocd.argoproj.io/sync-options: SkipDryRunOnMissingResource=true` — Avoid dry-run failures when CRDs are not yet present on first sync.

## Configuration

`values.yaml` currently holds **monitoring** and **grafana** keys copied from the **module3** chart pattern; **no module1 template references `.Values`**. The chart is fully **static** until those values are wired into templates or `values.yaml` is trimmed.

To customize the platform, edit the manifests under `templates/` (subscriptions, DSC component matrix) or refactor the chart to parameterize `values.yaml`.

## Deployment

### Helm

```bash
helm install module1 ./module1
```

Resources land in `redhat-ods-operator`, `openshift-operators`, and cluster scope for `DataScienceCluster`. Upgrade with:

```bash
helm upgrade module1 ./module1
```

### GitOps (Argo CD)

Point an Application at this chart path. Recommended ordering:

1. Sync **operator subscriptions** (default wave).
2. Wait for **`default-dsci`** phase **Ready** (created by the operator, not this chart).
3. Sync **`default-dsc`** (wave `2`).

## Verification

**Operators**

```bash
oc get pods -n redhat-ods-operator
oc get subscription rhods-operator -n redhat-ods-operator
oc get csv -n redhat-ods-operator | grep rhods
```

**Global initialization**

```bash
oc get dsci default-dsci -o jsonpath='{.status.phase}{"\n"}'
```

**Data science cluster**

```bash
oc get datasciencecluster default-dsc -o jsonpath='{.status.phase}{"\n"}'
oc get datasciencecluster default-dsc -o yaml
```

**Application layer** (after phase `Ready`)

```bash
oc get pods -n redhat-ods-applications
oc get pods -n rhods-notebooks
```

Expect dashboard and pipeline-related pods in **Running** state when components are fully reconciled.

## Troubleshooting

| Symptom | Things to check |
|---------|------------------|
| DSC stuck `Progressing` | `oc logs -f deployment/rhods-operator -n redhat-ods-operator`; CSV install complete; cluster resources |
| DSC not created / Argo sync error | CRD not installed yet; use `SkipDryRunOnMissingResource` or delay DSC to wave `2` |
| `default-dsci` not Ready | Operator logs; storage class; monitoring namespace conflicts |
| KServe / serving issues | Service Mesh operator installed; review `kserve` and mesh docs for your deployment mode |
| Chart differs from lab console | Compare `templates/openshiftai/dsc.yaml` to lab YAML; merge intentional deltas |

## Related charts

| Chart | Focus |
|-------|--------|
| **module2** | GPU Operator, NFD, time-slicing |
| **module3** | User-workload monitoring, Grafana operator |

## Maintainers

See `Chart.yaml` for chart version and maintainer contact.
