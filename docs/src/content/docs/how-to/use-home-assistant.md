---
title: Show the homelab status in Home Assistant
description: Read Prometheus from Home Assistant and show services, node usage and ArgoCD apps in a dashboard.
sidebar:
  order: 14
---

Home Assistant runs on its own VM with Home Assistant OS on `prox-01`, created outside OpenTofu, and is reached at `https://ha.home.cervant.net` through Nginx Proxy Manager. It reads the homelab status from Prometheus with its built-in `rest` integration.

| File | Goes to |
|------|---------|
| `home-assistant/packages/homelab.yaml` | `/config/packages/homelab.yaml`: the sensors |
| `home-assistant/dashboards/homelab.yaml` | The raw configuration of a dashboard |

Nothing deploys these files: copy them again after changing them.

## Access to Prometheus

`prometheus.home.cervant.net` only routes `GET /api/v1/query`. Every other path returns `404`, so the Prometheus UI still needs a port-forward. There is no authentication: anyone who can reach the Gateway can run queries.

## Set up

1. Make Home Assistant use Pi-hole as its DNS server. From the **Terminal & SSH** add-on:

   ```bash
   ha dns options --servers dns://192.168.10.150
   ha dns restart
   nslookup prometheus.home.cervant.net   # 192.168.10.201
   ```

2. Install the **File editor** add-on (called an app in recent versions) in Home Assistant.
3. In `/config/configuration.yaml` (`/homeassistant/configuration.yaml` in File editor), load the packages directory. If `homeassistant:` already exists, add only `packages` to it:

   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```

4. Copy `home-assistant/packages/homelab.yaml` to `/config/packages/homelab.yaml`.
5. Check the configuration and restart:

   ```bash
   ha core check
   ha core restart
   ```

6. In **Settings → Dashboards**, add a dashboard from scratch. The default **Overview** can't be replaced this way.
7. Open it, select the pencil, then **⋮ → Raw configuration editor**. Replace everything with `home-assistant/dashboards/homelab.yaml` and save.

The badges at the top only appear when something needs attention, such as a service down or the disk above 80%. Selecting a service opens it.

## Add a service

1. Add the probe to `blackbox-exporter/values.yaml`. See [Add an uptime probe](/how-to/use-monitoring/#add-an-uptime-probe).
2. Copy a `binary_sensor` in `packages/homelab.yaml` and change its `name`, `unique_id` and both `metric.target` values to the probe's name.
3. Copy a `tile` in the **Services** section of `dashboards/homelab.yaml` and change its entity, name, icon and URL.

## Troubleshooting

```bash
ha core logs | grep -iE 'rest|homelab|prometheus' | tail
```

The sensors are only created after the first successful query, and Home Assistant waits longer between each retry. Restart it after fixing a connection problem.

| Symptom | Cause |
|---------|-------|
| `Entity not found` on every sensor, and `DNS server returned answer with no data` in the logs | Home Assistant isn't using Pi-hole, so Cloudflare answers for the internal name. Set the DNS server as in step 1 and restart |
| `Entity not found` on every sensor, with no `rest` errors in the logs | The package isn't loaded: check `packages` in `configuration.yaml` and the path of `homelab.yaml` |
| Every sensor is `unavailable` | Home Assistant can't reach Prometheus. Check that Hyperion is up |
| One service is `unavailable` | Prometheus has no `probe_success` for that `target` |

Home Assistant runs on `prox-01`, so it can't report that host being down.
