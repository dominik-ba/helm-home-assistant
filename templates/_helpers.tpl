{{/*
Expand the name of the chart.
*/}}
{{- define "home-assistant.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "home-assistant.fullname" -}}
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

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "home-assistant.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "home-assistant.labels" -}}
helm.sh/chart: {{ include "home-assistant.chart" . }}
{{ include "home-assistant.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "home-assistant.selectorLabels" -}}
app.kubernetes.io/name: {{ include "home-assistant.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "home-assistant.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "home-assistant.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Fail early when values still use the flat sidecar image keys from chart < 0.3.0
(e.g. backupShipper.repository); they moved under <sidecar>.image.
*/}}
{{- define "home-assistant.validateValues" -}}
{{- range $sidecar := list "backupShipper" "matter" "pythonMatterServer" }}
{{- $v := index $.Values $sidecar }}
{{- range $key := list "repository" "tag" "pullPolicy" }}
{{- if hasKey $v $key }}
{{- fail (printf "%s.%s moved to %s.image.%s in chart 0.3.0" $sidecar $key $sidecar $key) }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{/*
ha-mcp names and labels. The pods get their own app.kubernetes.io/name value: the Home
Assistant Service and StatefulSet select on name + instance only, so ha-mcp pods must
not carry the same name label.
*/}}
{{- define "home-assistant.haMcp.fullname" -}}
{{- printf "%s-ha-mcp" (include "home-assistant.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "home-assistant.haMcp.selectorLabels" -}}
app.kubernetes.io/name: {{ printf "%s-ha-mcp" (include "home-assistant.name" .) | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "home-assistant.haMcp.labels" -}}
helm.sh/chart: {{ include "home-assistant.chart" . }}
{{ include "home-assistant.haMcp.selectorLabels" . }}
app.kubernetes.io/component: ha-mcp
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Fail early when ha-mcp is enabled without the Secret holding its token.
*/}}
{{- define "home-assistant.haMcp.validate" -}}
{{- if and .Values.haMcp.enabled (not .Values.haMcp.existingSecret) }}
{{- fail "haMcp.enabled requires haMcp.existingSecret (a Secret with the key HOMEASSISTANT_TOKEN)" }}
{{- end }}
{{- if and .Values.haMcp.enabled .Values.haMcp.ingress.enabled (not .Values.haMcp.ingress.host) }}
{{- fail "haMcp.ingress.enabled requires haMcp.ingress.host" }}
{{- end }}
{{- end }}
