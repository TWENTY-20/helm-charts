# Migration Guide: 4.x -> 5.0.0

Chart version `5.0.0` changes how YouTrack receives its JVM options and base URL, and adds a readiness probe.
It is required for YouTrack `2026.3` and later. Chart versions `4.5.0` and older do not start with YouTrack `2026.3`,
because the image no longer ships `bin/youtrack.sh` and its `configure` command.

Also follow the official JetBrains upgrade procedure: [Upgrade a Docker Installation](https://www.jetbrains.com/help/youtrack/server/upgrade-with-docker-image.html).
The "Upgrade YouTrack" section of the [README](README.md) describes the full procedure.

## What Changed

### 1. JVM options are passed via `JETBRAINS_YOUTRACK_OPTS`

Before `5.0.0`, the chart rendered a ConfigMap `youtrack.jvmoptions` and mounted it over `/opt/youtrack/conf/youtrack.jvmoptions`.
Starting with `5.0.0`, the chart no longer creates that ConfigMap and no longer mounts it.
The options are passed to the YouTrack container as the environment variable `JETBRAINS_YOUTRACK_OPTS`.
`/opt/youtrack/conf/youtrack.jvmoptions` stays owned by YouTrack. Chart options are applied after it and take precedence.

- `config.options` keeps working as before. Entries are written 1:1, each single-quoted by the chart.
- Options containing a single quote (`'`) are rejected at render time.
- The chart rejects a manually set `JETBRAINS_YOUTRACK_OPTS` in `env`. Use `config.options` instead.
- The ConfigMap checksum annotation on the StatefulSet pod template was removed. Changes to `config.baseUrl`, `service.port` or `config.options` change the pod template and still trigger a rolling restart.

### 2. `config.mountStrategy` was removed

`config.mountStrategy` (`subPath` or `copy`) no longer has any effect, because there is no JVM options file to mount.
Remove it from your values. It is ignored if it stays in place.

### 3. Reserved JVM options were renamed

The chart now sets these YouTrack system properties itself:

| Set by the chart | From value |
|---|---|
| `-Djetbrains.youtrack.baseUrl` | `config.baseUrl` |
| `-Djetbrains.youtrack.port` | `service.port` |

Do not set them in `config.options`; rendering fails.

The legacy options `-Dbase-url` and `-Dlisten-port` (YouTrack before `2026.3`) are rejected as well, so remove them from `config.options`:

```yaml
# Before (4.x)
config:
  baseUrl: "https://youtrack.example.com"
  options:
    - -Dbase-url=https://youtrack.example.com   # remove
    - -Dlisten-port=8080                        # remove
    - -Xmx2048m

# After (5.0.0)
config:
  baseUrl: "https://youtrack.example.com"
  options:
    - -Xmx2048m
```

Use `config.baseUrl` and `service.port` instead of the two legacy options.

### 4. Init containers changed

The chart-managed init container `init-<name>` (which ran `youtrack.sh configure`) was removed.
An init container is now rendered only when needed:

- `init-shared-volume`, when `persistence.sharedVolume.enabled=true` (unchanged).
- `init-jmx-exporter`, only when `metrics.enabled=true`. It downloads the JMX exporter agent and copies its configuration.

`extraInitContainers` are rendered before `init-jmx-exporter`. If you used `extraInitContainers` to run `youtrack.sh configure`, remove that step.
`initContainerResources` now applies to the chart-managed init containers (JMX exporter, shared volume).

### 5. Readiness probe (enabled by default)

The YouTrack container has a readiness probe since `5.0.0`. A pod only becomes ready (Service endpoint, `helm --wait`, Flux `Ready`) once YouTrack's web server answers.

```yaml
readinessProbe:
  enabled: true
  path: /
  initialDelaySeconds: 5
  periodSeconds: 5
  timeoutSeconds: 3
  failureThreshold: 3
  successThreshold: 1
```

- Keep `path: /`. It answers in normal operation and in the configuration wizard of a fresh installation.
  Do not use API paths such as `/api/config`: they return `503` until the wizard is completed, so a fresh installation would never become ready.
- If you need the old behavior (ready as soon as the container starts), set `readinessProbe.enabled: false`.

### 6. New `env` value for the YouTrack container

`env` is a list of Kubernetes `EnvVar` entries, passed 1:1 to the YouTrack container (like `docker run -e`).
It is needed for the upgrade backup confirmation described below. The chart ships the entry with `value: "false"` in `values.yaml`.
Set it to `"true"` only after you have created a matched backup, and set it back to `"false"` once the upgrade succeeded.

```yaml
env:
  - name: JETBRAINS_YOUTRACK_UPGRADE_BACKUP_CONFIRMED
    value: "false"
```

## What You Need To Do

1. Remove `config.mountStrategy` from your values.
2. Remove `-Dbase-url` and `-Dlisten-port` from `config.options`. Keep `config.baseUrl` and `service.port` as they are.
3. Remove any `-Djetbrains.youtrack.baseUrl` or `-Djetbrains.youtrack.port` you set manually in `config.options`.
4. Remove any custom init container that ran `youtrack.sh configure`.
5. Check the readiness probe. The default (`path: /`) works for most setups. Disable it with `readinessProbe.enabled: false` only if you need the old behavior.
6. If you upgrade from a YouTrack version earlier than `2026.3`, follow the upgrade steps below.

## Upgrading YouTrack From a Version Earlier Than 2026.3

JetBrains requires a matched backup before the first start of `2026.3` and later. The chart has a confirmation switch for this.

**Prerequisites**
- Follow the [recommended upgrade path](https://www.jetbrains.com/help/youtrack/server/upgrade-with-docker-image.html#upgrade-matrix). YouTrack `2026.3` can be upgraded from Docker installations of `2025.1` or later; upgrade `2025.1` and `2025.2` to `2025.3` first.
- An external Hub must first be [migrated to the built-in Hub](https://www.jetbrains.com/help/youtrack/server/migration-to-built-in-hub.html) in `2026.2` or earlier.
- Verify that your license supports the upgrade.

**Procedure**
1. [Create a matched backup](https://www.jetbrains.com/help/youtrack/server/back-up-the-database.html) of Hub and YouTrack and copy it to a secure location.
2. Check any explicit `-Xmx` in `config.options` against the memory limit (`resources.limits.memory`). A migrated `-Xmx` stays in effect and overrides percentage-based heap sizing.
3. Set the backup confirmation and upgrade the chart:
   ```yaml
   env:
     - name: JETBRAINS_YOUTRACK_UPGRADE_BACKUP_CONFIRMED
       value: "true"
   ```
   This asserts that you have made the backup; it does not verify it. Without it, YouTrack prints backup guidance and exits with code `3`. The pod restarts until you supply the confirmation, and your data stays untouched.
4. Monitor the pod logs (`kubectl logs <pod> -c <container>`). Hub starts first, followed by YouTrack. During startup, unavailable routes return `503`.
5. After the upgrade succeeds, set the value back to `"false"` (or remove the entry) and upgrade the chart again. If it remains `"true"`, a later restore of a backup from a version earlier than `2026.3` skips the confirmation.

If YouTrack refuses to start after the upgrade, restore the matched Hub and YouTrack backup. Do not switch back to the previous image with the changed databases. See [Restore a YouTrack Installation](https://www.jetbrains.com/help/youtrack/server/restore-docker-image-installation.html).

## Example: Values Before and After

```yaml
# 4.x
config:
  name: configmap
  baseUrl: "https://youtrack.example.com"
  mountStrategy: copy          # remove
  options:
    - -Dbase-url=https://youtrack.example.com   # remove
    - -Xmx2048m
service:
  port: 8080
```

```yaml
# 5.0.0
config:
  name: configmap              # still used as base name for the metrics ConfigMap (<name>-metrics)
  baseUrl: "https://youtrack.example.com"
  options:
    - -Xmx2048m
service:
  port: 8080
readinessProbe:
  enabled: true
  path: /
env:
  - name: JETBRAINS_YOUTRACK_UPGRADE_BACKUP_CONFIRMED
    value: "false"   # "true" only after a matched backup, for the upgrade from < 2026.3
```

## Check Before Upgrading

Render the chart and verify the container environment and the init containers:

```bash
helm lint ./youtrack -f <values.yaml>
helm template <release> ./youtrack -f <values.yaml> | grep -A1 JETBRAINS_YOUTRACK_OPTS
helm upgrade <release> ./youtrack -n <namespace> -f <values.yaml> --dry-run
```

A render with `-Dbase-url`, `-Dlisten-port` or a single quote in `config.options` fails with an error message. Fix those entries before upgrading.
