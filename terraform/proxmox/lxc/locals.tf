locals {
  common_tags = ["terraform"]

  defaults = {
    template     = "debian-13-standard_13.6-1_amd64.tar.zst"
    cpu          = 2
    memory       = 2048
    disk         = 15
    gateway      = "192.168.10.1"
    dns          = ["192.168.10.150"]
    unprivileged = true
  }

  containers = {
    "swarm-01" = {
      description = "Docker Swarm node 01 | IP: 192.168.10.103"
      ip          = "192.168.10.103"
      id          = 103
      tags        = ["docker", "swarm"]
    },
    "swarm-02" = {
      description = "Docker Swarm node 02 | IP: 192.168.10.104"
      ip          = "192.168.10.104"
      id          = 104
      tags        = ["docker", "swarm"]
    },
    "github-runner-01" = {
      description = "Github Runner | IP: 192.168.10.111"
      ip          = "192.168.10.111"
      id          = 111
      tags        = ["github-runner"]
    },
    "lxc-monitoring-01" = {
      description = "Monitoring & Observability | IP: 192.168.10.114"
      ip          = "192.168.10.114"
      id          = 114
      cpu         = 4
      memory      = 4096
      disk        = 30
      tags        = ["monitoring", "observability", "dashboard", "logging"]
    },
    "lxc-core" = {
      description = "Core services: NPM, cloudflared | IP: 192.168.10.120"
      ip          = "192.168.10.120"
      id          = 120
      tags        = ["docker", "core", "proxy"]
    },
    "lxc-apps" = {
      description = "Self-hosted apps until they move to Kubernetes | IP: 192.168.10.121"
      ip          = "192.168.10.121"
      id          = 121
      tags        = ["docker", "apps"]
    },
    "pihole-01" = {
      description = "Pihole | IP: 192.168.10.150"
      ip          = "192.168.10.150"
      id          = 150
      tags        = ["dns", "pihole"]
    },
    "aldagin-playground" = {
      description = "Aldagin Playground | IP: 192.168.10.165"
      ip          = "192.168.10.165"
      id          = 165
      tags        = ["playground"]
    },
    "lxc-auth" = {
      description = "Authentication & Authorization | IP: 192.168.10.170"
      ip          = "192.168.10.170"
      id          = 170
      tags        = ["authentik", "sso"]
    }
  }

  containers_merged = {
    for name, cfg in local.containers :
    name => merge(
      local.defaults,
      cfg,
      {
        cpu            = try(cfg.cpu, local.defaults.cpu)
        memory         = try(cfg.memory, local.defaults.memory)
        disk           = try(cfg.disk, local.defaults.disk)
        template       = try(cfg.template, local.defaults.template)
        unprivileged   = try(cfg.unprivileged, local.defaults.unprivileged)
        nas_mountpoint = try(cfg.mountpoint, null)
        tags           = concat(local.common_tags, try(cfg.tags, []))
      }
    )
  }
}