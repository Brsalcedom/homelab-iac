---
title: Run services on LXC hosts
description: Add, publish, remove and back up Docker Compose services on lxc-core and lxc-apps, and bring a new LXC host into the same pattern.
sidebar:
  order: 3.5
---

`lxc-core` and `lxc-apps` each run one Compose stack: `docker/compose/lxc-<name>/compose.yaml`. A push to `main` that touches that directory deploys it. The `Deploy :: LXC <name>` workflow copies the directory to `/opt/<name>/compose` on the host, writes the stack's `.env` from Bitwarden, and runs `docker compose up -d --remove-orphans`. The first run on a new host also installs Docker.

What runs where, with ports and domains: [LXC hosts](/reference/lxc-hosts/).

Put a service on `lxc-core` only if other services depend on it. Self-hosted apps go to `lxc-apps`, either until they move to Kubernetes or for good, if they have to work when Hyperion is down, like [Mattermost](/how-to/use-mattermost/).

## Add a service

1. Add it to the host's `compose.yaml`:

   ```yaml
   services:
     myapp:
       image: example/myapp:1.4.2 # pinned; Renovate opens the update PRs
       restart: unless-stopped
       ports:
         - "8085:8080" # only on lxc-apps, see below
       environment:
         API_KEY: ${MYAPP_API_KEY:?MYAPP_API_KEY is required}
       volumes:
         - myapp_data:/data

   volumes:
     myapp_data:
   ```

   - **Image:** pin a version. Renovate only picks up files named `compose*.yaml`, which is why each host has a single file.
   - **Ports:** on `lxc-core`, don't publish ports for services that are only reached through Traefik. It forwards to the container name. On `lxc-apps`, publish the port: Traefik runs on another host.
   - **Volumes:** prefer named volumes. On first start Docker fills an empty named volume with what the image has at that path. An empty bind mount hides it, which breaks images that ship their app in the volume path.

   - **Config files:** keep them next to `compose.yaml`, mount their directory, and add the label `homelab.deploy-id: ${DEPLOY_ID:-manual}`, as `gatus` does. Each deploy replaces the directory and Compose doesn't notice changes in mounted files; the label makes it recreate the container.

2. If the service needs a secret, create it in Bitwarden Secrets Manager and add its id to `env_secrets` in the host's workflow (`.github/workflows/lxc-<name>.yaml`):

   ```yaml
   env_secrets: |
     0c320936-194d-4bf9-a536-b5260143cf82 > TUNNEL_TOKEN
     <secret id> > MYAPP_API_KEY
   ```

   Each line is `<secret id> > <NAME>`, and `NAME` ends up in the `.env`. Don't put comments inside the block: they become part of the line and break it. Use `${NAME:?...}` in the Compose file, so a missing secret fails the deploy instead of starting the service with an empty value.

3. Open a pull request. The **Validate** job runs `docker compose config` with placeholder values for the secrets. Merge to deploy.

## Publish it on `*.home.cervant.net`

1. Add the name under `cnames.traefik` in the `home.cervant.net` section of `pihole/records.yaml` (see [Manage internal DNS records](/how-to/manage-internal-dns/)).
2. In `docker/compose/lxc-core/traefik/dynamic/home.yaml`, add a router and a service:

   ```yaml
   http:
     routers:
       myapp:
         rule: Host(`myapp.home.cervant.net`)
         service: myapp
     services:
       myapp:
         loadBalancer:
           servers:
             - url: http://192.168.10.121:8085 # on lxc-core, http://<service>:<container port>
   ```

   Names under `lab.cervant.net` go in `lab.yaml`. For an HTTPS backend with a self-signed certificate, add `serversTransport: self-signed` under `loadBalancer`, as `portainer` does. HTTPS, the certificate and WebSockets need nothing else.

   On the pull request, the **Traefik config** job starts Traefik and fails if any host doesn't load. Once deployed, check it at `https://myapp.home.cervant.net` and in the dashboard, `https://traefik.home.cervant.net`.

To publish it on the internet instead, add a public hostname to the Cloudflare tunnel in the Cloudflare dashboard. cloudflared runs on `lxc-core` and shares its Compose network, so it reaches services there by container name (`http://<service>:<port>`) and services on other hosts by IP and published port. Enable **No TLS Verify** for self-signed backends.

## Remove a service

Delete it from `compose.yaml` and merge. `--remove-orphans` stops and removes its container on the next deploy. Its volumes stay. Remove them on the host once you don't need the data:

```bash
docker volume rm <project>_<volume>   # e.g. apps_myapp_data
```

## Logs and management

- **Dozzle** at `dozzle.home.cervant.net` shows the logs of every host that runs a Dozzle agent. It has no login yet, so anyone on the LAN can read them.
- **Portainer** at `portainer.home.cervant.net` manages `lxc-core` through its socket and the other hosts through Portainer agents.

Portainer's first start:

1. It asks for a setup token, which it prints in its log:

   ```bash
   docker logs core-portainer-1 2>&1 | grep -i token
   ```

2. You have 5 minutes to create the admin user. After that it shows *"Your Portainer instance timed out for security purposes"*. Run `docker restart core-portainer-1` and start again. The token changes on every restart.
3. Choose **Get Started** to register the local environment, and rename it to `lxc-core`. Leave Edge Compute off: every host is on the LAN.

## Add an LXC host to this pattern

1. Add the container to `terraform/proxmox/lxc/locals.tf` (see [Deploy LXC containers](/how-to/deploy-lxc-containers/)).
2. Create `docker/compose/lxc-<name>/compose.yaml` with `name: <name>` and the two agents:

   ```yaml
   name: <name>

   services:
     dozzle-agent:
       image: amir20/dozzle:<version>
       restart: unless-stopped
       command: agent
       ports:
         - "7007:7007"
       environment:
         DOZZLE_HOSTNAME: lxc-<name>
         DOZZLE_ENABLE_ACTIONS: "false"
         DOZZLE_ENABLE_SHELL: "false"
       volumes:
         - /var/run/docker.sock:/var/run/docker.sock:ro
         - dozzle_agent_data:/data

     portainer-agent:
       image: portainer/agent:<version>
       restart: unless-stopped
       ports:
         - "9001:9001"
       environment:
         AGENT_SECRET: ${PORTAINER_AGENT_SECRET:?PORTAINER_AGENT_SECRET is required}
       volumes:
         - /var/run/docker.sock:/var/run/docker.sock
         - /var/lib/docker/volumes:/var/lib/docker/volumes

   volumes:
     dozzle_agent_data:
   ```

   Use the same versions as `lxc-core`.

3. Copy `.github/workflows/lxc-apps.yaml` to `lxc-<name>.yaml`, and change the name, the paths, `lxc_name`, `stack`, `runtime_path` and the concurrency group. `lxc_name` must match the key in `locals.tf`: the workflow reads the IP from there.
4. Add the agent to `DOZZLE_REMOTE_AGENT` in `docker/compose/lxc-core/compose.yaml`, comma-separated: `"192.168.10.121:7007|lxc-apps,<ip>:7007|lxc-<name>"`.
5. Merge. The deploy that runs on the merge push fails at `check-ssh`, because the container doesn't exist until the `Tofu :: Proxmox LXC` apply is approved. Once it is, run `Deploy :: LXC <name>` by hand.
6. In Portainer, go to **Environments → Add environment → Docker Standalone → Agent**, with the name `lxc-<name>` and the address `<ip>:9001`.

## Back up and restore a volume

Stop the service first, so databases aren't copied mid-write:

```bash
cd /opt/<name>/compose
docker compose stop <service>
tar -C /var/lib/docker/volumes -czf /root/<volume>.tgz <volume>
docker compose start <service>
```

Copy the archive off the container. Destroying the LXC deletes `/root` along with the volumes.

To restore into a fresh volume, for example after moving a service to another host:

```bash
docker compose stop <service>
tar -xzf <volume>.tgz -C /tmp
cp -a /tmp/<old volume>/_data/. /var/lib/docker/volumes/<new volume>/_data/
docker compose start <service>
```

## Troubleshooting

| Symptom | Cause and fix |
|---------|---------------|
| Deploy fails with `Cannot reach <ip> over SSH` | The host is down or doesn't exist yet. After creating it, wait for the `Tofu :: Proxmox LXC` apply, then run the deploy by hand |
| Deploy fails with `required variable ... is missing a value` | The secret isn't in the workflow's `env_secrets`, or its Bitwarden id is wrong |
| A run stays **Queued** with no jobs while the runner is idle | GitHub didn't start it. Dispatch the workflow again; the stuck run can be ignored |
| `502 Bad Gateway` from Traefik | The service points at `<host ip>:<port>` for a port that isn't published. On `lxc-core`, use the Compose service name |
| `404 page not found` from Traefik | No router has that name. Check it in the dashboard |
| Home Assistant answers `400 Bad Request` | It doesn't trust Traefik. Set it in **Settings → System → Network**, see [step 6 of its setup](/how-to/use-home-assistant/#set-up) |
| Traefik serves `TRAEFIK DEFAULT CERT` | It couldn't get the certificate. Look for `ACME` in its log: usually the Cloudflare token |
| Portainer: *"timed out for security purposes"* | `docker restart core-portainer-1`, then create the admin within 5 minutes |
| Dozzle shows a host in red | Its agent isn't running or port `7007` isn't reachable from `lxc-core` |
| A new host answers from `192.168.10.0/24` but not from other subnets | Another device may hold the IP, or the gateway still has its old ARP entry. Check from `prox-01` with `arping -c3 -I vmbr0 <ip>`: more than one MAC means a conflict |
