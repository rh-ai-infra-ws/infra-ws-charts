# module3 — Grafana & LLM-D monitoring

Helm chart for **Module 3**: turn on **user-workload monitoring**, install the **Grafana Operator**, deploy a **Grafana** instance, and load an **LLM-D Performance Dashboard** for **vLLM** and inference-pool metrics.

This chart does **not** deploy llm-d. You need a running inference stack that exposes Prometheus metrics (and `ServiceMonitor` / `PodMonitor` if you rely on user-workload scraping). Lab steps: **ai50-labs-instruction** → `docs/3-distributed-inference/`.

## What gets installed

| Item | Namespace |
|------|-----------|
| Grafana Operator (`community-operators`, channel `v5`) | `openshift-operators` |
| `cluster-monitoring-config` (`enableUserWorkload: true`) | `openshift-monitoring` |
| `Grafana`, datasource, dashboard `llm-d-lab` | `grafana` |

**You must create separately:**

- `Secret` **`grafana-auth-secret`** in `grafana` with key **`token`** (Bearer token for Thanos)
- **llm-d / vLLM** workloads and monitors in your inference namespace
- If the cluster already has a custom `cluster-monitoring-config`, merge into `values.yaml` → `monitoring.userWorkload.configYaml` instead of overwriting

## Install order

1. User-workload monitoring (Argo CD sync wave **0**)
2. Grafana Operator (wait for CRDs)
3. `grafana-auth-secret`
4. Grafana instance, datasource, dashboard (sync wave **2**)

## Deploy

Use Helm release name **`grafana`** so instance labels match the datasource and dashboard selectors.

```bash
# Create the auth secret before or right after the namespace exists
oc create secret generic grafana-auth-secret -n grafana \
  --from-literal=token="<prometheus-bearer-token>"

helm template ./module3 | oc apply -f -
```

If Grafana CRDs are not ready on first install, set `grafana.enabled: false`, upgrade once the operator CSV is installed, then set `grafana.enabled: true` again.

**GitOps:** the Application needs access to **`openshift-monitoring`**. Sync monitoring before Grafana CRs.

## Configuration (`values.yaml`)

| Key | Default | Notes |
|-----|---------|--------|
| `monitoring.userWorkload.enabled` | `true` | Cluster monitoring ConfigMap |
| `monitoring.userWorkload.syncWave` | `"0"` | Argo CD wave |
| `monitoring.userWorkload.configYaml` | `enableUserWorkload: true` | Merge if the cluster already customizes this |
| `grafana.enabled` | `true` | `Grafana` CR only |
| `grafana.createNamespace` | `true` | |
| `grafana.namespace` | `grafana` | |

`GrafanaDatasource` and `GrafanaDashboard` are always rendered (not tied to `grafana.enabled`). The `grafana.spec` block in values is not used by templates today—the Grafana CR uses inline lab settings (OpenShift oauth-proxy, anonymous admin).

Datasource URL: `https://thanos-querier.openshift-monitoring.svc:9091`

## Dashboard

**LLM-D Performance Dashboard** (`llm-d-lab`) — latency (TTFT, E2E), throughput, KV cache, queues, and EPP pool metrics (`inference_pool_*` with `name="llm-d-gaie"`). Filters: **model**, **namespace**.

## Verify

```bash
oc get configmap cluster-monitoring-config -n openshift-monitoring -o yaml | grep enableUserWorkload
oc get pods -n openshift-user-workload-monitoring
oc get csv -n openshift-operators | grep grafana
oc get grafana,grafanadatasource,grafanadashboard,route -n grafana
```

Open the Grafana route and open **LLM-D Performance Dashboard**. If panels are empty, check that llm-d is running and metrics exist (`vllm:*` on the model server).

## Common issues

| Problem | Check |
|---------|--------|
| No data | llm-d not running; missing `ServiceMonitor`; wrong dashboard variables |
| Datasource error | `grafana-auth-secret` missing or invalid token |
| Grafana CR stuck | Operator CRDs; Helm release name must be `grafana` |
| Argo sync on monitoring CM | RBAC for `openshift-monitoring`; merge existing ConfigMap content |

## See also

- [module1](../module1/) — OpenShift AI platform  
- [module2](../module2/) — GPU stack  

Maintainers: `Chart.yaml`.
