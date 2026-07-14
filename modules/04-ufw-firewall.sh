# Module: UFW firewall setup

if ! is_installed ufw; then
    log_info "Installing UFW..."
    apt install -y ufw
fi

SSH_PORT=$(state_get SSH_PORT "22")
log_info "Configuring UFW with SSH on port $SSH_PORT"

# Defaults
ufw default deny incoming
ufw default allow outgoing

# SSH is always allowed
ufw allow "$SSH_PORT/tcp" comment 'SSH'

# Web traffic
if ui_yesno "Web Ports" "Open ports 80 (HTTP) and 443 (HTTPS) for web traffic?"; then
    ufw allow 80/tcp comment 'HTTP'
    ufw allow 443/tcp comment 'HTTPS'
    log_info "Opened ports 80/443"
fi

# Additional ports
EXTRA_PORTS=$(ui_inputbox "Additional Ports" \
    "Additional ports to open? (comma-separated, e.g. 8080,25565 or leave empty):" "")

if [[ -n "$EXTRA_PORTS" ]]; then
    IFS=',' read -ra PORTS <<< "$EXTRA_PORTS"
    for port in "${PORTS[@]}"; do
        port=$(echo "$port" | tr -d ' ')
        if validate_port "$port"; then
            ufw allow "$port/tcp" comment "Custom"
            log_info "Opened port $port/tcp"
        else
            log_warn "Skipping invalid port: $port"
        fi
    done
fi

# Enable firewall
ufw --force enable
log_success "UFW firewall enabled"

state_set UFW_CONFIGURED true
