---
title: Show the homelab status in Home Assistant
description: Read Prometheus from Home Assistant and show services, node usage and ArgoCD apps in a card.
sidebar:
  order: 14
---

Home Assistant runs on its own VM with Home Assistant OS on `prox-01`, created outside OpenTofu, and is reached at `https://ha.home.cervant.net` through Nginx Proxy Manager. It reads the homelab status from Prometheus with its built-in `rest` integration.

| File | Goes to |
|------|---------|
| `home-assistant/packages/homelab.yaml` | `/config/packages/homelab.yaml`: the sensors |
| `home-assistant/cards/homelab.yaml` | A **Manual** card in a dashboard |

Nothing deploys these files: copy them again after changing them.

## Access to Prometheus

`prometheus.home.cervant.net` only routes `GET /api/v1/query`. Every other path returns `404`, so the Prometheus UI still needs a port-forward. There is no authentication: anyone who can reach the Gateway can run queries.

## Set up

1. Install the **File editor** add-on (called an app in recent versions) in Home Assistant.
2. In `/config/configuration.yaml`, load the packages directory. If `homeassistant:` already exists, add only `packages` to it:

   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```

3. Copy `home-assistant/packages/homelab.yaml` to `/config/packages/homelab.yaml`.
4. In **Developer tools → YAML**, run **Check configuration**, then restart Home Assistant.
5. Edit a dashboard, add a **Manual** card and paste `home-assistant/cards/homelab.yaml`.

## Add a service

1. Add the probe to `blackbox-exporter/values.yaml`. See [Add an uptime probe](/how-to/use-monitoring/#add-an-uptime-probe).
2. Copy a `binary_sensor` in `packages/homelab.yaml` and change its `name`, `unique_id` and both `metric.target` values to the probe's name.
3. Add the entity to the `glance` card.

## Troubleshooting

| Symptom | Cause |
|---------|-------|
| Every sensor is `unavailable` | Home Assistant can't reach Prometheus. Check that Home Assistant uses Pi-hole (`192.168.10.150`) as DNS server, and that Hyperion is up |
| One service is `unavailable` | Prometheus has no `probe_success` for that `target` |

Home Assistant runs on `prox-01`, so it can't report that host being down.
