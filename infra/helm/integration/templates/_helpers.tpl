{{/*
integration chart helpers
*/}}

{{- define "integration.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "integration.fullname" -}}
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

{{- define "integration.labels" -}}
helm.sh/chart: {{ include "integration.name" . }}-{{ .Chart.Version | replace "+" "_" }}
{{ include "integration.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "integration.selectorLabels" -}}
app.kubernetes.io/name: {{ include "integration.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "integration.mongo.fullname" -}}
{{- printf "%s-mongo" (include "integration.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "integration.mongo.selectorLabels" -}}
app.kubernetes.io/name: {{ include "integration.name" . }}-mongo
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
