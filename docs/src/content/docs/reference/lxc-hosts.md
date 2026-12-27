---
title: LXC hosts
description: What runs on each LXC container, how it is deployed, and its ports, internal domains, volumes and secrets.
sidebar:
  order: 6
---

Services that don't run on Kubernetes run as Docker Compose stacks on LXC containers. Each host has one directory under `docker/compose/`. To add or change a service, see [Run services on LXC hosts](/how-to/run-services-on-lxc-hosts/).

## Hosts

| Host | IP | ID | Runs | Deployed by |
|------|----|----|------|-------------|
| `lxc-core` | `192.168.10.120` | 120 | Traefik, cloudflared, Dozzle, Portainer | `Deploy :: LXC core`, on push to `main` |
| `lxc-apps` | `192.168.10.121` | 121 | LittleLink, BentoPDF, Gatus, Mattermost, Dozzle agent, Portainer agent | `Deploy :: LXC apps`, on push to `main` |
| `lxc-auth` | `192.168.10.170` | 170 | Authentik | `Bootstrap :: LXC auth`, manual |
| `pihole-01` | `192.168.10.150` | 150 | Pi-hole, installed natively without Docker | Records only: `Pi-hole :: DNS records` |
| `github-runner-01` | `192.168.10.111` | 111 | GitHub Actions self-hosted runner | Manual, see [Set up the GitHub self-hosted runner](/how-to/setup-github-runner/) |

`lxc-core` holds what everything else depends on and should stay small. `lxc-apps` holds self-hosted apps until they move to Kubernetes, and Mattermost, which stays there so the chat works when Hyperion is down. It has 3 GiB of memory instead of the default 2, to leave room for Mattermost.

## Services

| Service | Host | Port on the host | Reached at |
|---------|------|------------------|------------|
| Traefik | `lxc-core` | `80`, `443` | Every name that points at `traefik` in `pihole/records.yaml`; its dashboard at `traefik.home.cervant.net` |
| cloudflared | `lxc-core` | none | Outbound only. Tunnel routes are set in the Cloudflare dashboard |
| Dozzle | `lxc-core` | not published | `dozzle.home.cervant.net` → `http://dozzle:8080` |
| Portainer | `lxc-core` | not published | `portainer.home.cervant.net` → `https://portainer:9443` |
| LittleLink | `lxc-apps` | `8190` | `links.home.cervant.net` → `http://192.168.10.121:8190`; public at `links.cervant.net` through the Cloudflare tunnel |
| BentoPDF | `lxc-apps` | `8080` | `pdf.home.cervant.net` → `http://192.168.10.121:8080` |
| Gatus | `lxc-apps` | `8081` | `status.home.cervant.net` → `http://192.168.10.121:8081`; Home Assistant reads it by IP |
| [Mattermost](/how-to/use-mattermost/) | `lxc-apps` | `8065` | `mattermost.home.cervant.net` → `http://192.168.10.121:8065` |
| Dozzle agent | `lxc-apps` | `7007` | Dozzle on `lxc-core` |
| Portainer agent | `lxc-apps` | `9001` | Portainer on `lxc-core` |
| Authentik | `lxc-auth` | `9000`, `9443` | |

The `→` column is the address Traefik forwards to. Services on `lxc-core` are reached by container name, because Traefik shares the Compose network with them. Services on other hosts are reached by IP and published port.

Traefik reads its hosts from `docker/compose/lxc-core/traefik/dynamic/`. It gets the `*.home.cervant.net` and `*.lab.cervant.net` certificates from Let's Encrypt through a DNS record in Cloudflare. Its dashboard shows every host and whether it loaded, has no login, and can't change anything. Its access log is in Dozzle.

Dozzle and Portainer run once, on `lxc-core`, and see the other hosts through agents:

- **Dozzle agent:** listed in `DOZZLE_REMOTE_AGENT` in `docker/compose/lxc-core/compose.yaml`. It has actions and shell disabled. Every Dozzle image ships the same TLS certificate, so the agent can't tell our hub from any other client on the LAN.
- **Portainer agent:** added once in the Portainer UI as a **Docker Standalone → Agent** environment (`<ip>:9001`). It only accepts a Portainer server with the same `AGENT_SECRET`.

## Volumes

Compose prefixes volume names with the project name (`name:` in `compose.yaml`). They live in `/var/lib/docker/volumes/<volume>/_data` on the host, and are deleted with the container if the LXC is destroyed.

| Volume | Holds | Back up |
|--------|-------|---------|
| `core_traefik_acme` | Traefik certificates | No, it requests them again |
| `core_portainer_data` | Portainer users, settings and environments | Yes |
| `core_dozzle_data` | Dozzle settings | No |
| `apps_dozzle_agent_data` | Dozzle agent state | No |
| `apps_gatus_data` | Gatus check history | No |
| `apps_mattermost_db` | Mattermost messages, users and settings | Yes |
| `apps_mattermost_data` | Files uploaded to Mattermost | Yes |

## Secrets

The deploy workflow reads them from Bitwarden Secrets Manager and writes them to `/opt/<name>/compose/.env` on the host (mode `600`).

| Variable | Used by | Listed in |
|----------|---------|-----------|
| `TUNNEL_TOKEN` | cloudflared | `lxc-core.yaml` |
| `CF_DNS_API_TOKEN` | Traefik, for the certificates. Same Bitwarden secret as `CLOUDFLARE_API_TOKEN` in [Hyperion](/reference/environment-variables/#hyperion) | `lxc-core.yaml` |
| `PORTAINER_AGENT_SECRET` | Portainer (`lxc-core`) and Portainer agent (`lxc-apps`) | `lxc-core.yaml`, `lxc-apps.yaml` |
| `MATTERMOST_DB_PASSWORD` | Mattermost and its PostgreSQL | `lxc-apps.yaml` |
| `LXC_SSH_PRIVATE_KEY` | The deploy job, to reach the host over SSH. Also deploys to Home Assistant | `lxc-compose-deploy.yaml`, `home-assistant.yaml` |

## Files on the host

| Path | Content |
|------|---------|
| `/opt/<name>/compose/compose.yaml` | Copy of `docker/compose/lxc-<name>/compose.yaml`, replaced on every deploy |
| `/opt/core/compose/traefik/` | Traefik configuration, from `docker/compose/lxc-core/traefik/` |
| `/opt/apps/compose/gatus/` | Gatus configuration, from `docker/compose/lxc-apps/gatus/` |
| `/opt/<name>/compose/.env` | Secrets for the stack, rewritten on every deploy |

`<name>` is `core` or `apps`. Changes made by hand under `/opt/<name>/compose` are lost on the next deploy.
