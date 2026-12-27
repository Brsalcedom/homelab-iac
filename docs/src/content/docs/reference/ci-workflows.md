---
title: CI workflows
description: GitHub Actions workflows in .github/workflows, their triggers and runners.
sidebar:
  order: 5
---

Jobs that reach the LAN run on the [self-hosted runner](/how-to/setup-github-runner/): the OpenTofu, bootstrap and deploy jobs inside the `brsalcedom/homelab-ci` image, and the jobs that push to zot directly on the runner's Docker. Everything else runs on GitHub-hosted runners.

## Infrastructure

| Workflow | File | Trigger | Runner |
|----------|------|---------|--------|
| Tofu :: Proxmox VM | `tofu-proxmox-vm.yaml` | Push to `main` on `terraform/proxmox/vm/**`, manual | self-hosted |
| Tofu :: Proxmox LXC | `tofu-proxmox-lxc.yaml` | Push to `main` on `terraform/proxmox/lxc/**`, manual | self-hosted |
| Tofu :: k8s hyperion | `tofu-k8s-hyperion.yaml` | Push to `main` on `terraform/proxmox/infraestructure/hyperion**`, manual | self-hosted |
| Bootstrap :: LXC auth | `lxc-auth-bootstrap.yaml` | Manual | self-hosted |
| Deploy :: LXC core | `lxc-core.yaml` | Pull requests and push to `main` on `docker/compose/lxc-core/**`, manual | GitHub-hosted (**Validate**); self-hosted (**Deploy**) |
| Deploy :: LXC apps | `lxc-apps.yaml` | Pull requests and push to `main` on `docker/compose/lxc-apps/**`, manual | GitHub-hosted (**Validate**); self-hosted (**Deploy**) |
| Deploy :: Home Assistant | `home-assistant.yaml` | Pull requests and push to `main` on `home-assistant/**`, manual | GitHub-hosted (**Validate**); self-hosted (**Deploy**) |
| Pi-hole :: DNS records | `pihole-dns-sync.yaml` | Pull requests and push to `main` on `pihole/**`, manual | GitHub-hosted (**Validate**); self-hosted (**Diff** / **Apply**) |
| IaC :: Security Report | `iac-security-report.yml` | Pull requests on `terraform/**`, `cloudflare/**`, manual | GitHub-hosted |

The `Tofu ::` workflows have two jobs: **Plan** uploads `tfplan` as an artifact and **Apply** applies it. Every apply job waits for the `tofu-infra` environment.

The repository is public, so anyone signed in to GitHub can download the `tfplan` artifact while it exists (1 day). A plan holds the whole prior state and every variable value, so it is encrypted with OpenTofu's plan encryption: AES-GCM, with the key derived through PBKDF2 from `TOFU_PLAN_PASSPHRASE` in Bitwarden. Both jobs pass it in `TF_ENCRYPTION`; without it, `tofu apply` refuses the plan. Only CI sets `TF_ENCRYPTION`, so plans made on a workstation stay unencrypted, and the state in R2 is not encrypted.

`Pi-hole :: DNS records` validates `pihole/records.yaml`, then shows the diff against Pi-hole on pull requests and applies it on `main` (see [Manage internal DNS records](/how-to/manage-internal-dns/)). The self-hosted job is skipped for pull requests from forks.

The `Deploy :: LXC` workflows call the reusable `lxc-compose-deploy.yaml`: **Validate** runs `docker compose config` on the stack, and **Deploy** (not on pull requests) installs Docker on the host if missing, syncs `docker/compose/lxc-<name>/` to `/opt/<name>/compose` and runs `docker compose up -d --remove-orphans`. On `lxc-core`, the **Traefik config** job runs first: it starts Traefik and checks that it loads every host in `traefik/dynamic/`. They also run when the reusable workflow or `.github/tasks/lxc-compose-deploy.yml` change.

`Deploy :: Home Assistant` checks the files with Home Assistant's own image, then copies the ones that changed over the SSH of its add-on and restarts it if needed (see [Show the homelab status in Home Assistant](/how-to/use-home-assistant/)).

`Tofu :: k8s hyperion` also runs the bootstrap task before planning. Changes to `.github/tasks/` or to `kubernetes/applications/` don't trigger it; run it by hand when the bootstrap secrets need to be applied again.

## Docs

| Workflow | File | Trigger | Runner |
|----------|------|---------|--------|
| Docs | `docs.yaml` | Push to `main` on `docs/**` and `terraform/**/*.tf`, pull requests on `docs/**`, manual | GitHub-hosted; **Image** on self-hosted |

Jobs:

1. **Build**: runs terraform-docs into the reference pages, then `astro build`, and uploads `dist/` as an artifact.
2. **Cloudflare**: `wrangler deploy` of `dist/` to `docs.cervant.net`, with credentials from Bitwarden. Only on `main`.
3. **Image**: builds the nginx image with `dist/` and pushes `:sha-<commit>` and `:latest` to `zot.home.cervant.net/homelab-docs` and `ghcr.io/brsalcedom/homelab-docs`. Logs in to zot as `homelab-ci-push`, with the password from Bitwarden. Only on `main`.

ArgoCD Image Updater picks up the new `:latest` digest in zot and rolls out `docs.home.cervant.net`; the workflow doesn't touch the cluster.

On pull requests only the build runs.

## Repository housekeeping

| Workflow | File | Trigger |
|----------|------|---------|
| release-please | `release-please.yaml` | Push to `main`. The **Tag docs image** job runs on self-hosted when a release is created |
| Validate PR Title | `pr-title-check.yaml` | Pull requests (Conventional Commits) |
| PR assignment | `pr-auto-assign.yaml` | Pull requests |
| Label Sync | `label-sync.yaml` | `.github/labels.yml` changes, daily, pull requests |
