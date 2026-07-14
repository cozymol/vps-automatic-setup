#!/usr/bin/env bash
# Shared utilities for VPS setup wizard

set -euo pipefail

# State and log live outside /tmp so they survive a reboot (resume) and can
# be locked down - they contain API tokens and bouncer keys.
STATE_DIR="${STATE_DIR:-/var/lib/vps-setup}"
STATE_FILE="${STATE_FILE:-$STATE_DIR/state.env}"
LOG_FILE="${LOG_FILE:-$STATE_DIR/setup.log}"

state_init() {
    install -d -m 700 "$(dirname "$STATE_FILE")"
    touch "$STATE_FILE" "$LOG_FILE"
    chmod 600 "$STATE_FILE" "$LOG_FILE"
}

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# tee must not kill the script (set -e) when the log file is not writable yet
log_info() {
    echo -e "${BLUE}[INFO]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null || true
}

log_success() {
    echo -e "${GREEN}[OK]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null || true
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null || true
}

log_error() {
    { echo -e "${RED}[ERROR]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null || true; } >&2
}

die() {
    log_error "$@"
    exit 1
}

require_root() {
    if [[ $EUID -ne 0 ]]; then
        die "This script must be run as root (use sudo)"
    fi
}

detect_os() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        . /etc/os-release
        OS_ID="$ID"
        OS_VERSION="$VERSION_ID"
        OS_CODENAME="${VERSION_CODENAME:-}"
    else
        die "Cannot detect OS - /etc/os-release not found"
    fi

    case "$OS_ID" in
        ubuntu|debian) ;;
        *) die "Unsupported OS: $OS_ID (only Ubuntu/Debian supported)" ;;
    esac
}

detect_arch() {
    local machine
    machine=$(uname -m)
    case "$machine" in
        x86_64|amd64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *) die "Unsupported architecture: $machine" ;;
    esac
}

state_set() {
    local key="$1" value="$2"
    touch "$STATE_FILE"
    if grep -q "^${key}=" "$STATE_FILE" 2>/dev/null; then
        # Escape sed replacement metacharacters (\ & |) in the value
        local escaped
        escaped=$(printf '%s' "$value" | sed -e 's/[\\&|]/\\&/g')
        sed -i "s|^${key}=.*|${key}=\"${escaped}\"|" "$STATE_FILE"
    else
        echo "${key}=\"${value}\"" >> "$STATE_FILE"
    fi
}

state_get() {
    local key="$1" default="${2:-}"
    if [[ -f "$STATE_FILE" ]] && grep -q "^${key}=" "$STATE_FILE"; then
        grep "^${key}=" "$STATE_FILE" | head -1 | cut -d'"' -f2
    else
        echo "$default"
    fi
}

state_load() {
    if [[ -f "$STATE_FILE" ]]; then
        # shellcheck source=/dev/null
        source "$STATE_FILE"
    fi
}

is_installed() {
    dpkg -s "$1" &>/dev/null
}

command_exists() {
    command -v "$1" &>/dev/null
}

backup_file() {
    local path="$1"
    if [[ -f "$path" ]]; then
        cp "$path" "${path}.bak.$(date +%s)"
    fi
}

validate_port() {
    local port="$1"
    [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1 && port <= 65535 ))
}

validate_path() {
    local path="$1"
    [[ "$path" == /* ]]
}

wait_for_container() {
    local name="$1" timeout="${2:-60}"
    local elapsed=0
    log_info "Waiting for container '$name' to be healthy..."
    while (( elapsed < timeout )); do
        local status
        status=$(docker inspect --format='{{.State.Status}}' "$name" 2>/dev/null || echo "missing")
        if [[ "$status" == "running" ]]; then
            log_success "Container '$name' is running"
            return 0
        fi
        sleep 2
        elapsed=$((elapsed + 2))
    done
    log_error "Container '$name' did not start within ${timeout}s"
    return 1
}

run_module() {
    local module_path="$1"
    local module_name
    module_name=$(basename "$module_path" .sh)

    log_info "━━━ Running module: ${module_name} ━━━"
    # shellcheck source=/dev/null
    source "$module_path"
    log_success "Module ${module_name} completed"
}

get_total_ram_mb() {
    awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo
}
