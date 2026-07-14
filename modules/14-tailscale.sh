# Module: Tailscale VPN installation

if ! ui_yesno "Tailscale VPN" "Install Tailscale VPN?"; then
    state_set TAILSCALE_INSTALLED false
    log_info "Tailscale installation skipped"
    return 0
fi

log_info "Installing Tailscale..."
curl -fsSL https://tailscale.com/install.sh | sh

ui_msgbox "Tailscale Authentication" "Tailscale will now authenticate.\nA URL will be shown - open it in your browser to log in."

log_info "Starting Tailscale authentication..."
tailscale up

TAILSCALE_IP=$(tailscale ip -4)
log_success "Tailscale connected with IP: $TAILSCALE_IP"

# Allow traffic from the tailnet, otherwise UFW blocks incoming
# connections (including SSH) over Tailscale
if command_exists ufw && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow in on tailscale0 comment 'Tailscale'
    log_info "UFW: allowed incoming traffic on tailscale0"
fi

state_set TAILSCALE_INSTALLED true
state_set TAILSCALE_IP "$TAILSCALE_IP"
log_success "Tailscale installation complete"
