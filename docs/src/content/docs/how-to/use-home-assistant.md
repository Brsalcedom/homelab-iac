---
title: Show the homelab status in Home Assistant
description: Combine Prometheus, Gatus and Proxmox VE in one Home Assistant dashboard, with a card per machine.
sidebar:
  order: 14
---

Home Assistant runs on its own VM with Home Assistant OS on `prox-01`, created outside OpenTofu, and is reached at `https://ha.home.cervant.net` through Traefik. Its dashboard joins three sources, one per domain:

| Source | Covers | How Home Assistant reads it |
|--------|--------|-----------------------------|
| Prometheus and blackbox_exporter, on Hyperion | Apps on Kubernetes, the Hyperion node, ArgoCD | `rest` integration |
| [Gatus](https://github.com/TwiN/gatus), on `lxc-apps` | Apps on LXC containers and VMs, and Proxmox's web UI | `rest` integration |
| Proxmox VE | Status, CPU and memory of every machine | Proxmox VE integration |

They don't depend on each other: if Hyperion is down, the LXC status still works.

| File | Goes to |
|------|---------|
| `home-assistant/packages/homelab.yaml` | `/config/packages/`: the sensors, and the entry of the dashboard in the sidebar |
| `home-assistant/dashboards/homelab.yaml` | `/config/dashboards/`: the dashboard |
| `home-assistant/custom_templates/homelab.jinja` | `/config/custom_templates/`: the widget for Android |

A push to `main` that changes them runs `Deploy :: Home Assistant`, which copies them over SSH. It checks the configuration and restarts Home Assistant, unless only the dashboard changed. If the check or the restart fails, it puts the previous files back. On pull requests it only validates them, with Home Assistant's own check.

Only these files come from Git. Everything set up in the UI, such as integrations, users and other dashboards, stays in Home Assistant. The dashboard can't be edited in the UI, and changes made by hand to these files are overwritten the next time the workflow deploys. A file deleted from the repository has to be deleted in Home Assistant too.

## Access to Prometheus

`prometheus.home.cervant.net` only routes `GET /api/v1/query`. Every other path returns `404`, so the Prometheus UI still needs a port-forward. There is no authentication: anyone who can reach the Gateway can run queries.

## Access to Gatus

Gatus serves its page and API on `http://192.168.10.121:8081`, and at `status.home.cervant.net` through Traefik. Home Assistant reads it by IP, so it still works when Traefik or Pi-hole are down.

## Set up

1. Make Home Assistant use Pi-hole as its DNS server. From the **Terminal & SSH** add-on:

   ```bash
   ha dns options --servers dns://192.168.10.150
   ha dns restart
   nslookup prometheus.home.cervant.net   # 192.168.10.201
   ```

2. Let the deploy in. In the configuration of the **Terminal & SSH** add-on (called an app in recent versions):
   - **Authorized keys:** the public key of the key that deploys to the LXC hosts. It is in `/root/.ssh/authorized_keys` on any of them.
   - **Network:** set the SSH port to `22`. It is off by default.

   Leave the password empty, so only the key works, and restart the add-on.
3. In `/config/configuration.yaml`, load the packages directory. If `homeassistant:` already exists, add only `packages` to it:

   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```

4. Run the `Deploy :: Home Assistant` workflow by hand. It restarts Home Assistant, and **Homelab** appears in the sidebar.
5. Connect Proxmox. As root on `prox-01`, create a read-only user and a token, and copy the token's value:

   ```bash
   pveum user add homeassistant@pve
   pveum acl modify / --roles PVEAuditor --users homeassistant@pve
   pveum user token add homeassistant@pve ha --privsep 0
   ```

   Then, in **Settings → Devices & services → Add integration → Proxmox VE**:

   | Field | Value |
   |-------|-------|
   | Authentication method | `PVE` |
   | Host | `prox-01.home.cervant.net` |
   | Port | `8006` |
   | Username | `homeassistant`, without `@pve` |
   | Verify SSL certificate | On |
   | API token | On |
   | Token ID | `ha`, not `homeassistant@pve!ha` |
   | Token secret | The token's value (a UUID) |

   When it asks for names and areas, select **Skip and finish**: the dashboard uses the entity names that come from the original ones.
6. Let Traefik in. In **Settings → System → Network → HTTP server**, turn on **Trust X-Forwarded-For** and add `192.168.10.120` (`lxc-core`) to **Trusted proxies**. Saving restarts Home Assistant: confirm the new settings within 5 minutes, or it goes back to the previous ones. Until then, `ha.home.cervant.net` answers `400 Bad Request`, so do this at `http://192.168.10.100`.

The badges at the top only appear when something needs attention, such as an unhealthy app or the disk above 80%. Selecting a service opens it.

## On the phone

Android widgets can't show a dashboard, so the home screen gets a **Template** widget with a summary: what is down, how many machines and services are up, and the usage of `prox-01` and `hyperion-01`. For the detail, open the same dashboard in the app.

1. Long-press the home screen and add the **Template** widget of Home Assistant.
2. Paste this, check the preview and save. Start with a text size of 14.

   ```jinja
   {% from 'homelab.jinja' import widget %}
   {{ widget() }}
   ```

   The widget itself is in `custom_templates/homelab.jinja`, so changing it doesn't need the phone.
3. Android updates widgets every 30 minutes. For live updates, turn on **notification access** for Home Assistant in the Android settings. It lets the app read your notifications and uses more battery. Without it, tap the widget to refresh it.

Away from home the widget only updates if the phone can reach `ha.home.cervant.net`.

## Add a service

1. Add the check:
   - **On Kubernetes:** a target in `blackbox-exporter/values.yaml`. See [Add an uptime probe](/how-to/use-monitoring/#add-an-uptime-probe).
   - **On an LXC container or a VM:** an endpoint in `docker/compose/lxc-apps/gatus/config.yaml`, with the machine as its `group`.
2. In `packages/homelab.yaml`, copy a `binary_sensor` of the same source. Change its `name`, `unique_id`, and in both templates the `metric.target` (Prometheus) or the `key` (Gatus). The key is `<group>_<name>` in lowercase, with dashes for spaces: `lxc-core_traefik-certificate`.
3. In `dashboards/homelab.yaml`, copy a `tile` in the card of its machine, or in **Kubernetes → Services**, and change its entity, name, icon and URL. Add it to its group too, under `services` in `custom_templates/homelab.jinja`.

In a Gatus condition, use `[STATUS] == 200` or `any(200, 204)`, not `[STATUS] < 300`: when the connection fails the status is `0`, so the endpoint would show as up.

## Add a machine

The Proxmox VE integration finds new machines on its own. Copy an LXC card in `dashboards/homelab.yaml` and replace the machine's name in its entities, with underscores for dashes: `lxc-auth` is `binary_sensor.lxc_auth_status`, `sensor.lxc_auth_cpu_usage` and `sensor.lxc_auth_memory_usage_percentage`. Add it to `machines` in `custom_templates/homelab.jinja` too.

## Troubleshooting

```bash
ha core logs | grep -iE 'rest|homelab|prometheus' | tail
```

The sensors are only created after the first successful query, and Home Assistant waits longer between each retry. Restart it after fixing a connection problem.

| Symptom | Cause |
|---------|-------|
| The deploy fails with `Cannot reach 192.168.10.100 over SSH` | The **Terminal & SSH** add-on isn't running, or its port or authorized key isn't set. See step 2 |
| `Entity not found` on every sensor, and `DNS server returned answer with no data` in the logs | Home Assistant isn't using Pi-hole, so Cloudflare answers for the internal name. Set the DNS server as in step 1 and restart |
| `Entity not found` on every sensor, with no `rest` errors in the logs | The package isn't loaded: check `packages` in `configuration.yaml` and the path of `homelab.yaml` |
| The Kubernetes sensors are `unavailable` | Home Assistant can't reach Prometheus. Check that Hyperion is up |
| The LXC and VM app sensors are `unavailable` | Home Assistant can't reach Gatus. Check `docker logs apps-gatus-1` on `lxc-apps` |
| Every app behind Traefik is down | Traefik or Pi-hole is: Gatus reaches those apps through their domain |
| CPU, memory or status of a machine says `Entity not found` | The Proxmox VE integration isn't set up, or it gave the entity another name: look the machine up in **Settings → Devices & services → Proxmox VE** |
| One service is `unavailable` | Prometheus has no `probe_success` for that `target`, or Gatus no endpoint with that `key` |

Home Assistant runs on `prox-01`, so it can't report that host being down.
