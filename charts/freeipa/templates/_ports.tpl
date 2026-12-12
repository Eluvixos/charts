{{/*
Service ports. Dogtag internal ports (7389/8443/9443) are never exposed.
UDP 88/464 exposure shape under hostUsers:false is a D18 spike readout
item; the ports are declared so the spike can prove or refute them.
*/}}
{{- define "freeipa.servicePorts" -}}
{{- if .Values.dns.enabled }}
- name: dns-udp
  port: 53
  targetPort: dns-udp
  protocol: UDP
- name: dns-tcp
  port: 53
  targetPort: dns-tcp
  protocol: TCP
{{- end }}
- name: http
  port: 80
  targetPort: http
  protocol: TCP
- name: https
  port: 443
  targetPort: https
  protocol: TCP
- name: ldap
  port: 389
  targetPort: ldap
  protocol: TCP
- name: ldaps
  port: 636
  targetPort: ldaps
  protocol: TCP
- name: kerberos-tcp
  port: 88
  targetPort: kerberos-tcp
  protocol: TCP
- name: kerberos-udp
  port: 88
  targetPort: kerberos-udp
  protocol: UDP
- name: kpasswd-tcp
  port: 464
  targetPort: kpasswd-tcp
  protocol: TCP
- name: kpasswd-udp
  port: 464
  targetPort: kpasswd-udp
  protocol: UDP
{{- end -}}
