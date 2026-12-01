{{- define "youtrack.initContainerMetricsScript" -}}
jmx_config_source="/jmx-exporter-config/jmx_exporter.yaml"
jmx_config_init_target="/jmx-exporter/jmx_exporter.yaml"
jmx_config_source_log="jmx-exporter-config/jmx_exporter.yaml"
jmx_config_target_log="opt/youtrack/jmx-exporter/jmx_exporter.yaml"
jmx_logging_source="/jmx-exporter-config/jmx_logging.properties"
jmx_logging_init_target="/jmx-exporter/jmx_logging.properties"
jmx_logging_source_log="jmx-exporter-config/jmx_logging.properties"
jmx_logging_target_log="opt/youtrack/jmx-exporter/jmx_logging.properties"
jmx_agent_url={{ .Values.metrics.jarUrl | quote }}
jmx_agent_init_target="/jmx-exporter/jmx_prometheus_javaagent.jar"
jmx_agent_target_log="opt/youtrack/jmx-exporter/jmx_prometheus_javaagent.jar"

# Log helpers: steps plain, success green, errors red (ANSI colors).
info() { printf '[JMX Exporter] %s\n' "$1"; }
ok() { printf '\033[32m[JMX Exporter] %s\033[0m\n' "$1"; }
fail() { printf '\033[31m[JMX Exporter] ERROR: %s\033[0m\n' "$1" >&2; exit 1; }

info "Copy config: ${jmx_config_source_log} -> ${jmx_config_target_log}"
cp "${jmx_config_source}" "${jmx_config_init_target}" \
  || fail "Could not copy ${jmx_config_source_log}"
ok "Config copied: ${jmx_config_target_log}"

info "Copy logging config: ${jmx_logging_source_log} -> ${jmx_logging_target_log}"
cp "${jmx_logging_source}" "${jmx_logging_init_target}" \
  || fail "Could not copy ${jmx_logging_source_log}"
ok "Logging config copied: ${jmx_logging_target_log}"

info "Download java agent: ${jmx_agent_url} -> ${jmx_agent_target_log}"
curl -fsSL --retry 3 --connect-timeout 10 \
  -o "${jmx_agent_init_target}" \
  "${jmx_agent_url}" \
  || fail "Download failed: ${jmx_agent_url} (check metrics.jarUrl and egress to the URL)"
ok "Java agent ready: ${jmx_agent_target_log}"
{{- end }}
