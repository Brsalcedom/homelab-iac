---
title: Use Mattermost
description: Set up, configure, back up and upgrade the self-hosted Mattermost on lxc-apps.
sidebar:
  order: 15
---

Mattermost Team Edition runs on `lxc-apps` at `https://mattermost.home.cervant.net`, only reachable from the LAN. It stays outside Kubernetes on purpose, so the chat works when Hyperion is down. The `mattermost` and `mattermost-db` (PostgreSQL) services are in `docker/compose/lxc-apps/compose.yaml`.

## Set up (once)

1. Generate the database password with `openssl rand -hex 32`. It goes inside a URL, so keep it to letters and digits.
2. Save it in Bitwarden Secrets Manager, and add its id to `env_secrets` in `.github/workflows/lxc-apps.yaml`:

   ```yaml
   <secret id> > MATTERMOST_DB_PASSWORD
   ```

3. Merge, wait for `Deploy :: LXC apps`, and create an account right away: the first one becomes the system admin. Later accounts need an invite link, because open sign-up is off.

Team Edition has no login with Pocket ID, so accounts are local to Mattermost.

PostgreSQL only reads the password when its volume is empty. To change it later, run `ALTER USER` in the database as well as updating Bitwarden.

## Change settings

The `MM_*` variables in the Compose file win over the System Console, which shows them as read-only. Any other setting is changed in the System Console and saved in PostgreSQL.

Plugins are off to save memory, so Playbooks, Calls and Boards aren't available. Webhooks, slash commands and bots work without them. To turn plugins on, set `MM_PLUGINSETTINGS_ENABLE` to `"true"`, and raise `mem_limit` and `GOMEMLIMIT` if needed.

Push notifications go through Mattermost's public test proxy, without the text of the message.

## Reset a password

There is no SMTP server, so Mattermost can't send reset emails. On `lxc-apps`:

```bash
cd /opt/apps/compose
docker compose exec mattermost mmctl --local user change-password <user> --password '<new-password>'
```

## Back up

Nothing backs it up automatically. Copy `apps_mattermost_db` and `apps_mattermost_data` together, with `mattermost` and `mattermost-db` stopped, as in [Back up and restore a volume](/how-to/run-services-on-lxc-hosts/#back-up-and-restore-a-volume).

## Upgrade

The image follows the 11.7 Extended Support Release, supported until 2027-05-15, and Renovate only proposes 11.7 patches. To move to the next ESR, back up, read its upgrade notes, and change the image and `allowedVersions` in `renovate.json` together. Database migrations run on start.
