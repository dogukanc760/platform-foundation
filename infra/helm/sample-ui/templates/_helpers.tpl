{{/*
sample-ui chart helpers
*/}}

{{- define "sample-ui.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "sample-ui.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "sample-ui.labels" -}}
helm.sh/chart: {{ include "sample-ui.name" . }}-{{ .Chart.Version | replace "+" "_" }}
{{ include "sample-ui.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "sample-ui.selectorLabels" -}}
app.kubernetes.io/name: {{ include "sample-ui.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Per-module labels: modül adını component olarak ekler
*/}}
{{- define "sample-ui.moduleLabels" -}}
{{ include "sample-ui.labels" . }}
app.kubernetes.io/component: {{ .moduleName }}
{{- end }}

{{- define "sample-ui.moduleSelectorLabels" -}}
{{ include "sample-ui.selectorLabels" . }}
app.kubernetes.io/component: {{ .moduleName }}
{{- end }}
