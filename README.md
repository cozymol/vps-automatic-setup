# VPS Automatic Setup

Interactive setup wizard for fresh VPS deployments. Configures a production-ready server with hardening, reverse proxy, CrowdSec security, and Docker containers in minutes.

## Quick Start

```bash
curl -sSL https://raw.githubusercontent.com/cozymol/vps-automatic-setup/main/setup.sh | sudo bash
```

Or clone and run:

```bash
git clone https://github.com/cozymol/vps-automatic-setup.git
cd vps-automatic-setup
sudo bash setup.sh
```

## Requirements

- Fresh **Ubuntu 22.04/24.04** or **Debian 12** VPS
- Root access (or sudo)
- ARM64 or x86_64 architecture
- Internet connection

## What It Does

The wizard guides you through:

| Module | Description |
|--------|-------------|
| 00 - System Base | Updates, timezone, remove fail2ban |
| 01 - User Setup | Hostname, user creation, SSH keys |
| 02 - SSH Hardening | Custom port, key-only auth |
| 03 - Swap Setup | Optional swap file |
| 04 - UFW Firewall | Deny incoming, open needed ports |
| 05 - Sysctl Hardening | Kernel security parameters |
| 06 - Docker Install | Docker CE + Compose + log rotation |
| 07 - Docker Networks | Custom bridge networks |
| 08 - Container Dir | /opt/containers with proper permissions |
| 09 - Reverse Proxy | **Traefik** (with Cloudflare SSL) or **NPM** |
| 10 - CrowdSec | Intrusion detection with console enrollment |
| 11 - Firewall Bouncer | Native iptables bouncer |
| 12 - Proxy Bouncer | Traefik plugin or NPM integration |
| 13 - Discord Notifications | CrowdSec alerts to Discord |
| 14 - Tailscale | Optional VPN setup |
| 15 - Unattended Upgrades | Automatic security updates |
| 16 - Container Selection | Deploy from 17+ app templates |
| 17 - Log Rotation | Automated log cleanup |
| 18 - MOTD Banner | Custom login information |

## Available Containers

- **Dashboard**: Heimdall, Portainer, Dozzle
- **Infrastructure**: Watchtower, AdGuard Home
- **Media**: Jellyfin, Radarr, Sonarr, SABnzbd, qBittorrent
- **Productivity**: SearXNG (with VPN), Filebrowser, Forgejo, Linkwarden, Nextcloud, Open Notebook
- **Sync**: Resilio Sync

All containers are automatically configured with:
- Correct Traefik labels (or NPM port mappings)
- Proper Docker network attachment
- CrowdSec middleware for public-facing services
- Wildcard SSL via Cloudflare DNS challenge

## Architecture

```
vps-automatic-setup/
├── setup.sh          # Main orchestrator
├── lib/              # Shared functions (UI, networking, Docker)
├── modules/          # Individual setup steps
└── templates/        # Config file templates
```

## Design Principles

- **Interactive**: whiptail TUI with plain-text fallback
- **Modular**: Skip any step, run modules independently
- **Idempotent**: Safe to re-run
- **Secure**: SSH hardening, UFW, CrowdSec, sysctl tuning
- **Two proxy paths**: Traefik (recommended) or NPM (simpler)

## Key Technical Details

- **Traefik static IP**: Uses `.254` in the Docker subnet to prevent IP allocation conflicts with the CrowdSec bouncer plugin
- **Docker log rotation**: Always configured (`daemon.json` with 50MB/3 files)
- **SSH restart deferred**: Config is applied but SSH only restarts at the very end to prevent disconnection
- **CrowdSec network mode**: Follows the reverse proxy choice (Docker network for Traefik, host mode for NPM)

## License

MIT
