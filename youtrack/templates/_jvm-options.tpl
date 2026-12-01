{{- /*
JVM options for JETBRAINS_YOUTRACK_OPTS.
The image launcher splits this variable with xargs, so every option is wrapped in
single quotes to keep options with spaces intact. The entrypoint passes
conf/youtrack.jvmoptions (owned by YouTrack) first and JETBRAINS_YOUTRACK_OPTS last;
later options win, so chart options take precedence.
*/ -}}
{{- define "youtrack.jvmOptions" -}}
{{- $baseUrl := trim (toString .Values.config.baseUrl) }}
{{- if not $baseUrl }}
{{- fail "config.baseUrl must be set to a non-empty URL." }}
{{- end }}
{{- $options := list (printf "-Djetbrains.youtrack.baseUrl=%s" $baseUrl) (printf "-Djetbrains.youtrack.port=%v" .Values.service.port) }}
{{- if .Values.metrics.enabled }}
{{- $options = append $options "-Djava.util.logging.config.file=/opt/youtrack/jmx-exporter/jmx_logging.properties" }}
{{- $options = append $options (printf "-javaagent:/opt/youtrack/jmx-exporter/jmx_prometheus_javaagent.jar=%v:/opt/youtrack/jmx-exporter/jmx_exporter.yaml" .Values.metrics.port) }}
{{- end }}
{{- range $option := .Values.config.options }}
{{- $optionString := trim (toString $option) }}
{{- if $optionString }}
{{- if regexMatch "^-Djetbrains\\.youtrack\\.baseUrl=.*$" $optionString }}
{{- fail "Do not set -Djetbrains.youtrack.baseUrl in config.options. Set config.baseUrl instead." }}
{{- end }}
{{- if regexMatch "^-Djetbrains\\.youtrack\\.port=.*$" $optionString }}
{{- fail "Do not set -Djetbrains.youtrack.port in config.options. Set service.port instead." }}
{{- end }}
{{- if regexMatch "^-D(base-url|listen-port)=.*$" $optionString }}
{{- fail "-Dbase-url and -Dlisten-port are no longer supported by YouTrack 2026.3+. Remove them from config.options; use config.baseUrl and service.port instead." }}
{{- end }}
{{- if contains "'" $optionString }}
{{- fail (printf "config.options must not contain single quotes: %s" $optionString) }}
{{- end }}
{{- $options = append $options $optionString }}
{{- end }}
{{- end }}
{{- $quoted := list }}
{{- range $options }}
{{- $quoted = append $quoted (printf "'%s'" .) }}
{{- end }}
{{- join " " $quoted }}
{{- end }}
