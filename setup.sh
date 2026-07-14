#!/usr/bin/env bash
#
# VPS Automatic Setup Wizard
# https://github.com/cozymol/vps-automatic-setup
#
# Interactive setup script for fresh VPS deployments.
# Supports Ubuntu 22.04/24.04 and Debian 12 (ARM64 + x86_64)
#
# Usage:
#   curl -sSL https://raw.githubusercontent.com/cozymol/vps-automatic-setup/main/setup.sh | sudo bash
#   OR
#   git clone https://github.com/cozymol/vps-automatic-setup.git && cd vps-automatic-setup && sudo bash setup.sh
#

set -euo pipefail

SCRIPT_VERSION="1.0.0"

# Redirect stdin from terminal if running from pipe
if [[ ! -t 0 ]]; then
    exec < /dev/tty
fi

# Determine script directory
if [[ -n "${BASH_SOURCE[0]:-}" ]] && [[ -d "$(dirname "${BASH_SOURCE[0]}")/modules" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
    # Running from pipe - download repo
    echo "Downloading VPS setup wizard..."
    TMP_DIR=$(mktemp -d)
    if command -v git &>/dev/null; then
        git clone --depth 1 https://github.com/cozymol/vps-automatic-setup.git "$TMP_DIR" 2>/dev/null
    else
        curl -sSL "https://github.com/cozymol/vps-automatic-setup/archive/refs/heads/main.tar.gz" | \
            tar -xz -C "$TMP_DIR" --strip-components=1
    fi
    SCRIPT_DIR="$TMP_DIR"
    exec bash "$SCRIPT_DIR/setup.sh" "$@"
fi

export SCRIPT_DIR

# Source libraries
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/ui.sh"
source "$SCRIPT_DIR/lib/network.sh"
source "$SCRIPT_DIR/lib/docker.sh"

# Ensure root
require_root

# Detect system
detect_os
detect_arch

# Initialize state file (0600 - it will hold API tokens and bouncer keys)
state_init
state_set "SCRIPT_DIR" "$SCRIPT_DIR"
state_set "OS_ID" "$OS_ID"
state_set "OS_VERSION" "$OS_VERSION"
state_set "ARCH" "$ARCH"

# Welcome screen
ui_msgbox "VPS Automatic Setup v${SCRIPT_VERSION}" \
"Welcome to the VPS Setup Wizard!

This script will configure your fresh VPS with:
- System hardening (SSH, UFW, sysctl)
- Docker + Docker Compose
- Reverse Proxy (Traefik or NPM)
- CrowdSec + Bouncers
- Optional services and containers

Detected: ${OS_ID} ${OS_VERSION} (${ARCH})

Press OK to start."

# Module selection
MODULES=$(ui_checklist "Module Selection" "Select which modules to run:" \
    "00-system-base" "System update, timezone, cleanup" "ON" \
    "01-user-setup" "Create user, hostname, SSH keys" "ON" \
    "02-ssh-hardening" "SSH port and security config" "ON" \
    "03-swap-setup" "Configure swap file" "ON" \
    "04-ufw-firewall" "UFW firewall setup" "ON" \
    "05-sysctl-hardening" "Kernel security parameters" "ON" \
    "06-docker-install" "Docker + Compose + log rotation" "ON" \
    "07-docker-networks" "Create Docker networks" "ON" \
    "08-container-dir" "Container and data directories" "ON" \
    "09-reverse-proxy" "Traefik or NPM setup" "ON" \
    "10-crowdsec" "CrowdSec engine" "ON" \
    "11-firewall-bouncer" "CrowdSec firewall bouncer" "ON" \
    "12-proxy-bouncer" "CrowdSec proxy bouncer" "ON" \
    "13-discord-notifications" "Discord alerts for CrowdSec" "ON" \
    "14-tailscale" "Tailscale VPN" "OFF" \
    "15-unattended-upgrades" "Automatic security updates" "ON" \
    "16-container-selection" "Deploy containers" "ON" \
    "17-log-rotation" "Traefik log rotation" "ON" \
    "18-motd-banner" "Custom login banner" "ON")

# Parse selected modules and run them in order
MODULES_CLEAN=$(echo "$MODULES" | tr -d '"')

for module in $MODULES_CLEAN; do
    module_file="$SCRIPT_DIR/modules/${module}.sh"
    if [[ -f "$module_file" ]]; then
        run_module "$module_file"
    else
        log_warn "Module file not found: $module_file"
    fi
done

# Always run finalize
if [[ -f "$SCRIPT_DIR/modules/99-finalize.sh" ]]; then
    run_module "$SCRIPT_DIR/modules/99-finalize.sh"
fi

log_success "VPS Setup complete!"
