{{- define "eluvix-brain.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "eluvix-brain.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name (include "eluvix-brain.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "eluvix-brain.labels" -}}
app.kubernetes.io/name: {{ include "eluvix-brain.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "eluvix-brain.selectorLabels" -}}
app.kubernetes.io/name: {{ include "eluvix-brain.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
