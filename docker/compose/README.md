# Docker Compose by LXC

This directory groups compose stacks by target LXC role.

## Layout

- `lxc-auth/`: authentication services (e.g. Authentik)
- `lxc-core/`: services everything else depends on (Traefik, cloudflared, Dozzle, Portainer)
- `lxc-apps/`: self-hosted apps until they move to Kubernetes (LittleLink, BentoPDF, Gatus), Mattermost, which stays here, and the Dozzle and Portainer agents

`lxc-core` and `lxc-apps` each have one `compose.yaml`, deployed by
`.github/workflows/lxc-core.yaml` and `.github/workflows/lxc-apps.yaml` on every push to
`main` that touches them. Both call `.github/workflows/lxc-compose-deploy.yaml`, which runs
`.github/tasks/lxc-compose-deploy.yml`: it installs Docker if missing, replaces
`/opt/<name>/compose` on the host with the directory from the repo and runs
`docker compose up -d --remove-orphans`, so a service deleted from the file is stopped too.
Traefik's hosts are in `lxc-core/traefik/dynamic/`, one file per domain. On pull requests,
`.github/scripts/traefik-validate.sh` starts Traefik and checks that it loads all of them.

Secrets come from Bitwarden through the workflow's `env_secrets` and land in the stack's `.env`.