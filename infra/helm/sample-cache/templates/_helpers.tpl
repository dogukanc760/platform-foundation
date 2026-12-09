{{/*
sample-cache chart helpers
*/}}

{{- define "sample-cache.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "sample-cache.fullname" -}}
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

{{- define "sample-cache.labels" -}}
helm.sh/chart: {{ include "sample-cache.name" . }}-{{ .Chart.Version | replace "+" "_" }}
{{ include "sample-cache.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "sample-cache.selectorLabels" -}}
app.kubernetes.io/name: {{ include "sample-cache.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
