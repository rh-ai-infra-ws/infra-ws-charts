{{/*
Chart name, truncated to 63 chars.
*/}}
{{- define "grafana-olm.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Chart name and version for the chart label.
*/}}
{{- define "grafana-olm.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels for namespaced resources we create in the grafana instance namespace.
*/}}
{{- define "grafana-olm.instanceLabels" -}}
helm.sh/chart: {{ include "grafana-olm.chart" . }}
app.kubernetes.io/name: {{ include "grafana-olm.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
