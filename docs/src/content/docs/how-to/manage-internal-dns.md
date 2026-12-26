---
title: Manage internal DNS records
description: Add, change or remove *.home.cervant.net and *.lab.cervant.net records on Pi-hole through pihole/records.yaml.
sidebar:
  order: 11
---

The local DNS records of Pi-hole (`pihole-01`, `192.168.10.150`) are defined in `pihole/records.yaml`. The `Pi-hole :: DNS records` workflow shows the diff on pull requests and applies it on `main`.

:::caution
An apply replaces `dns.hosts`, `dns.cnameRecords` and `misc.dnsmasq_lines` as a whole. A record or dnsmasq line created by hand in the Pi-hole UI is removed on the next apply: add it to `records.yaml` or the task instead.
:::

## Pi-hole answers for whole domains

Besides the records, the apply sets `misc.dnsmasq_lines` to one `local=/<domain>/` per domain in `records.yaml`: `local=/home.cervant.net/` and `local=/lab.cervant.net/`. dnsmasq answers every name under those domains from its local records only: a name that isn't in `records.yaml` gets `NXDOMAIN`, and the query never reaches Cloudflare.

Without it, Pi-hole forwards unknown names to Cloudflare. `cervant.net` is signed with DNSSEC, and for a name that doesn't exist Cloudflare answers `NOERROR` with no records instead of `NXDOMAIN`. That breaks containers built on musl (Alpine): pods have `home.cervant.net` in their search list and `ndots:5`, so `grafana.com` is tried first as `grafana.com.home.cervant.net`. musl only moves on to the next search domain after `NXDOMAIN`; on the empty answer it gives up, and the lookup fails with `Could not resolve host`.

Records under these domains in Cloudflare are no longer visible from the LAN: a public name under `lab.cervant.net` also has to be in `records.yaml` to resolve at home. cert-manager isn't affected: it checks its DNS-01 records against `1.1.1.1`.

```bash
nslookup does-not-exist.home.cervant.net 192.168.10.150   # NXDOMAIN
```

## The file

```yaml
domains:
  home.cervant.net:
    hosts:              # A records: name -> IPv4
      hyperion-01: 192.168.10.201
    cnames:             # CNAME records, grouped by target
      hyperion-01:
        - argocd
        - docs
  lab.cervant.net:
    cnames:
      traefik.home.cervant.net.:
        - git
```

Names and CNAME targets are relative to the domain of their section. A name that ends in a dot is absolute and is used as is: above, `git.lab.cervant.net` points at `traefik.home.cervant.net`, in the other domain.

Each CNAME target must be defined in the file, as a host or as another alias, in any domain: dnsmasq only follows a CNAME whose target it knows locally, so every chain has to end at a host.

To add a domain, add a section under `domains`. Pi-hole then answers for all of it (see above).

## Add a record

- **App on Hyperion:** add its name under `cnames.hyperion-01` in `home.cervant.net`, the node that answers for the Cilium Gateway.
- **Service behind Traefik on `lxc-core`:** add its name under `cnames.traefik` in `home.cervant.net`, or under `cnames."traefik.home.cervant.net."` in `lab.cervant.net`, then add its host to Traefik (see [Run services on LXC hosts](/how-to/run-services-on-lxc-hosts/#publish-it-on-homecervantnet)).
- **New machine:** add it under `hosts` in `home.cervant.net` with its IP.

Open a pull request: the **Diff** job writes the changes to the job summary. Merge to apply.

## Run it by hand

The task needs the SSH key that is authorized on the LXC containers. From the repository root, on Linux:

```bash
export LXC_HOST=192.168.10.150 SSH_KEY_PATH=~/.ssh/id_ed25519
task --taskfile .github/tasks/pihole-dns-sync.yml render   # validate only, no SSH
task --taskfile .github/tasks/pihole-dns-sync.yml diff
task --taskfile .github/tasks/pihole-dns-sync.yml apply
```

The task downloads a pinned `yq` (Linux amd64) to `/tmp/pihole-dns/bin`, since the CI image doesn't ship it.

To see what Pi-hole has right now:

```bash
ssh root@192.168.10.150 "pihole-FTL --config dns.hosts; pihole-FTL --config dns.cnameRecords; pihole-FTL --config misc.dnsmasq_lines"
```

## How the apply works

1. **Validate:** turns every name into a full name, then checks that there is at least one domain, names are valid and unique, IPs are IPv4, and every CNAME chain ends at a host without loops.
2. **Render:** builds the three arrays: `"<ip> <host>"`, `"<alias>,<target>"` and one `"local=/<domain>/"` per domain.
3. **Diff:** reads the current arrays with `pihole-FTL --config` over SSH and compares them as sorted sets, so the order Pi-hole stores them in doesn't show up as a change.
4. **Apply:** if there is a diff, writes the arrays with `pihole-FTL --config <key> '<json>'` and reads them back to check they match.
