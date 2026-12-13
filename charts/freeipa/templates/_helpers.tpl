{{/*
Chart name / fullname. One release per FreeIPA server, so the release name
identifies the server (e.g. freeipa-ipa1, freeipa-ipa2).
*/}}
{{- define "freeipa.name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "freeipa.fullname" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "freeipa.labels" -}}
app.kubernetes.io/name: {{ include "freeipa.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
freeipa.axonwall.io/mode: {{ .Values.mode }}
freeipa.axonwall.io/realm: {{ .Values.realm | lower }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "freeipa.selectorLabels" -}}
app.kubernetes.io/name: {{ include "freeipa.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/* Short hostname = first label of the FQDN (PodSpec.hostname is a DNS label). */}}
{{- define "freeipa.hostname" -}}
{{- .Values.fqdn | splitList "." | first -}}
{{- end -}}

{{- define "freeipa.image" -}}
{{- printf "%s:%s@%s" .Values.image.repository .Values.image.tag .Values.image.digest -}}
{{- end -}}

{{/*
Fail-closed validation. Every rule here has a negative CI case under
ci/negative-*.yaml proving the render actually fails.
*/}}
{{- define "freeipa.validate" -}}
{{- $v := .Values -}}
{{- if not (has $v.mode (list "master" "replica")) -}}
{{- fail "mode must be master or replica (one Helm release per FreeIPA server)" -}}
{{- end -}}
{{- if not $v.realm -}}
{{- fail "realm is required: set realm to the permanent Kerberos realm, e.g. IDENTITY.EXAMPLE.COM" -}}
{{- end -}}
{{- if not $v.domain -}}
{{- fail "domain is required: set domain to a real subdomain or home.arpa (never .local)" -}}
{{- end -}}
{{- if not $v.fqdn -}}
{{- fail "fqdn is required: set fqdn to this server's permanent FQDN under domain" -}}
{{- end -}}
{{- if hasSuffix ".local" (lower $v.domain) -}}
{{- fail "domain must not end in .local: it collides with mDNS and FreeIPA naming rules; use a real subdomain or home.arpa (existing .local installs stay lightweight or migrate as a rebuild into a new realm)" -}}
{{- end -}}
{{- if hasSuffix ".local" (lower $v.realm) -}}
{{- fail "realm must not end in .LOCAL: realm is permanent and salts all Kerberos keys; use a real subdomain or HOME.ARPA" -}}
{{- end -}}
{{- if ne $v.realm (upper $v.realm) -}}
{{- fail "realm must be uppercase (Kerberos realm convention; FreeIPA derives it from the domain)" -}}
{{- end -}}
{{- if not (regexMatch "^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$" (lower $v.domain)) -}}
{{- fail "domain is not a valid DNS domain" -}}
{{- end -}}
{{- if not (hasSuffix (printf ".%s" (lower $v.domain)) (lower $v.fqdn)) -}}
{{- fail "fqdn must be under domain (e.g. ipa1.<domain>); FreeIPA identity is permanent, fix this before first install" -}}
{{- end -}}
{{- if not $v.secrets.dm.name -}}
{{- fail "secrets.dm.name is required: reference the Secret holding the Directory Manager password (no default credentials exist in this chart)" -}}
{{- end -}}
{{- if not $v.secrets.admin.name -}}
{{- fail "secrets.admin.name is required: reference the Secret holding the FreeIPA admin password (no default credentials exist in this chart)" -}}
{{- end -}}
{{- if and (eq $v.secrets.dm.name $v.secrets.admin.name) (eq $v.secrets.dm.key $v.secrets.admin.key) -}}
{{- fail "secrets.dm and secrets.admin must be different credentials: separate DM and admin passwords are required" -}}
{{- end -}}
{{- if eq $v.mode "replica" -}}
{{- if not $v.replica.masterFqdn -}}
{{- fail "replica.masterFqdn is required in replica mode: the existing server to join from" -}}
{{- end -}}
{{- if not $v.replica.otpSecretRef.name -}}
{{- fail "replica.otpSecretRef.name is required in replica mode: reference the Secret holding the one-time join password (never put the OTP in values)" -}}
{{- end -}}
{{- if ne $v.ca.mode "integrated" -}}
{{- fail (printf "ca.mode=%s is not supported on mode: replica: ca.mode is consumed only by the first server's (mode: master) install, so a non-integrated ca.mode on a replica would mount a Secret nothing reads and change nothing. A replica's CA behaviour is replica.setupCa only (Dogtag replicates from the master, including an external-CA-signed IPA CA); a ca-less replica would need per-replica leaf certificates, which this chart does not provide. Remove ca.mode/ca.external/ca.caLess from this release and set replica.setupCa instead" $v.ca.mode) -}}
{{- end -}}
{{- if or $v.ca.external.signer $v.ca.external.chainSecretName $v.ca.caLess.leafSecretName -}}
{{- fail "ca.external.* and ca.caLess.* must be empty on mode: replica: they are consumed only by the first server's (mode: master) install and would be silently ignored here. A replica's CA behaviour is replica.setupCa only; remove the stray ca.external/ca.caLess fields from this release" -}}
{{- end -}}
{{- end -}}
{{- if eq $v.ca.mode "external" -}}
{{- if eq (lower $v.ca.external.signer) "mkcert" -}}
{{- fail "ca.external.signer=mkcert cannot sign the IPA CA: mkcert issues leaf certificates only and its root has pathlen 0, so it cannot produce the subordinate CA certificate (CA:true, keyCertSign) FreeIPA external-CA install requires. Use a real CA (AD CS, step-ca, openssl lab root), or use ca.mode=ca-less where mkcert-minted leaf certificates are acceptable for lab/small deployments" -}}
{{- end -}}
{{- if not $v.ca.external.signer -}}
{{- fail "ca.external.signer is required in external CA mode: name the CA that signs the IPA subordinate CA certificate" -}}
{{- end -}}
{{- if not $v.ca.external.chainSecretName -}}
{{- fail "ca.external.chainSecretName is required in external CA mode: reference the Secret holding ipa-ca.crt (signed sub-CA cert) and ca-chain.crt (external chain); refusing to install without chain files" -}}
{{- end -}}
{{- end -}}
{{- if eq $v.ca.mode "ca-less" -}}
{{- if not $v.ca.caLess.leafSecretName -}}
{{- fail "ca.caLess.leafSecretName is required in ca-less mode: reference the Secret holding http.crt/http.key, ldap.crt/ldap.key and ca.crt; refusing to install without leaf certificates" -}}
{{- end -}}
{{- end -}}
{{- if $v.backup.enabled -}}
{{- if not $v.backup.destination -}}
{{- fail "backup.destination is required when backup.enabled: the operator-supplied upload URL for encrypted ipa-backup archives (no default destination exists)" -}}
{{- end -}}
{{- if not $v.backup.encryptionKeySecretRef.name -}}
{{- fail "backup.encryptionKeySecretRef.name is required when backup.enabled: archives are encrypted before upload, key custody is the operator's" -}}
{{- end -}}
{{- end -}}
{{- $sizeGi := 0 -}}
{{- if hasSuffix "Ti" $v.persistence.size -}}
{{- $sizeGi = mul (trimSuffix "Ti" $v.persistence.size | int) 1024 -}}
{{- else -}}
{{- $sizeGi = trimSuffix "Gi" $v.persistence.size | int -}}
{{- end -}}
{{- if lt $sizeGi 20 -}}
{{- fail "persistence.size must be at least 20Gi (FreeIPA + Dogtag state per replica)" -}}
{{- end -}}
{{- end -}}
