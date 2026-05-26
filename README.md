# OpenShift AI infrastructure workshop — Helm charts

GitOps-friendly Helm charts for the **OpenShift AI infrastructure workshop**. Each chart maps to one lab module and installs operators plus the custom resources needed for that step.

Companion lab instructions live in the **ai50-labs-instruction** repository (`docs/`).

## Charts

| Chart | Module | What it sets up |
|-------|--------|-----------------|
| [module1](./module1/) | Operator & components | Red Hat OpenShift AI operator, Service Mesh 3, `DataScienceCluster` |
| [module2](./module2/) | Accelerators | Node Feature Discovery, NVIDIA GPU Operator, GPU time-slicing |
| [module3](./module3/) | Inference observability | User-workload monitoring, Grafana Operator, LLM-D / vLLM dashboard |

Details, values, and troubleshooting for each chart are in that chart’s **README.md**.

## Suggested order

Install in module order. Later modules assume earlier ones are healthy (for example GPU workloads and Grafana metrics for llm-d).

```text
module1  →  module2  →  module3
```

## Quick start (Helm)

From this repository root:

```bash
helm install module1 ./module1
helm install module2 ./module2
helm install grafana ./module3   # release name "grafana" matches Grafana instance labels
```

Before **module3**, create the Prometheus token secret the datasource expects (see [module3/README.md](./module3/README.md)).

## GitOps

Charts include [Argo CD](https://argo-cd.readthedocs.io/) sync waves and options where install order matters (GPU node labeling, Grafana CRDs, cluster monitoring ConfigMap). Point one Application per chart, or a parent app that references each path, with permissions to manage `openshift-monitoring` for module3.

## Repository layout

```text
ai50-cluster-config/
├── README.md
├── module1/          # OpenShift AI platform
├── module2/          # GPU stack
└── module3/          # Grafana + LLM-D monitoring
```

## Maintainers

Chart metadata and contacts are in each chart’s `Chart.yaml`.
