# Module: Finalize setup

log_info "Finalizing setup..."

# Restart SSH to apply the new config.
# Ubuntu 22.10+ uses systemd socket activation: the listen port comes from a
# generator-created ssh.socket drop-in, so restarting only ssh.service would
# leave sshd on the old port. daemon-reload re-runs the generator, then the
# socket (if used) and the service both get restarted.
restart_ssh() {
    systemctl daemon-reload
    if systemctl is-enabled --quiet ssh.socket 2>/dev/null || systemctl is-active --quiet ssh.socket 2>/dev/null; then
        systemctl restart ssh.socket
        systemctl try-restart ssh.service 2>/dev/null || true
    else
        systemctl restart ssh 2>/dev/null || systemctl restart sshd
    fi
}

# Gather state for summary
HOSTNAME=$(state_get SETUP_HOSTNAME "$(hostname)")
SETUP_USER=$(state_get SETUP_USER)
SSH_PORT=$(state_get SSH_PORT "22")
UFW_STATUS=$(ufw status 2>/dev/null | head -1 || echo "unknown")
FRONTEND_NETWORK=$(state_get FRONTEND_NETWORK "N/A")
REVERSE_PROXY=$(state_get REVERSE_PROXY "none")
DOMAIN=$(state_get DOMAIN "N/A")
CROWDSEC_INSTALLED=$(state_get CROWDSEC_INSTALLED "false")
TAILSCALE_INSTALLED=$(state_get TAILSCALE_INSTALLED "false")
TAILSCALE_IP=$(state_get TAILSCALE_IP "N/A")
DISCORD_CONFIGURED=$(state_get DISCORD_CONFIGURED "false")
UNATTENDED_UPGRADES=$(state_get UNATTENDED_UPGRADES "false")
CONTAINERS_INSTALLED=$(state_get CONTAINERS_INSTALLED "none")
SSH_KEY_PATH=$(state_get SSH_KEY_PATH "N/A")

SUMMARY="=== VPS Setup Complete ===

Hostname:          ${HOSTNAME}
Username:          ${SETUP_USER}
SSH Port:          ${SSH_PORT}
SSH Key:           ${SSH_KEY_PATH}

UFW Firewall:      ${UFW_STATUS}
Docker Networks:   ${FRONTEND_NETWORK}

Reverse Proxy:     ${REVERSE_PROXY}
Domain:            ${DOMAIN}

CrowdSec:         $([ "$CROWDSEC_INSTALLED" = "true" ] && echo "active" || echo "not installed")
Discord Alerts:    $([ "$DISCORD_CONFIGURED" = "true" ] && echo "enabled" || echo "disabled")

Tailscale:         $([ "$TAILSCALE_INSTALLED" = "true" ] && echo "active ($TAILSCALE_IP)" || echo "not installed")

Auto-Updates:      $([ "$UNATTENDED_UPGRADES" = "true" ] && echo "enabled" || echo "disabled")

Containers:        ${CONTAINERS_INSTALLED}"

ui_msgbox "Setup Complete" "$SUMMARY"

# Apply the pending SSH config only with the user's consent - they may prefer
# to restart SSH themselves at a convenient time (or via the reboot below).
SSH_RESTART_PENDING=$(state_get SSH_RESTART_PENDING "false")
if [[ "$SSH_RESTART_PENDING" == "true" ]]; then
    if ui_yesno "Restart SSH now?" "Apply the new SSH config now (port ${SSH_PORT})?\n\nYour current session will stay alive, but NEW connections must use the new port. Keep this session open until you have verified access!\n\nChoose 'No' to apply it yourself later."; then
        restart_ssh
        state_set SSH_RESTART_PENDING false
        log_warn "SSH is now only accessible on port ${SSH_PORT}!"
        ui_msgbox "WARNING" "SSH is now only accessible on port ${SSH_PORT}!\n\nMake sure you can connect before closing this session:\n  ssh -p ${SSH_PORT} ${SETUP_USER}@$(hostname -I | awk '{print $1}')"
    else
        log_warn "SSH restart skipped - the new config (port ${SSH_PORT}) is NOT active yet"
        ui_msgbox "SSH Restart Skipped" "The new SSH config (port ${SSH_PORT}) is written but NOT active yet.\n\nApply it later with:\n  sudo systemctl daemon-reload\n  sudo systemctl restart ssh\n  (if ssh.socket is active: sudo systemctl restart ssh.socket)\n\nA reboot also applies it."
    fi
fi

if ui_yesno "Reboot" "Reboot now? (recommended for sysctl changes to fully apply$([[ "$(state_get SSH_RESTART_PENDING "false")" == "true" ]] && echo "; also activates the pending SSH config"))"; then
    log_info "Rebooting..."
    reboot
else
    log_info "Reboot skipped - some changes may require a reboot to take full effect"
    if [[ "$(state_get SSH_RESTART_PENDING "false")" == "true" ]]; then
        log_warn "Reminder: SSH still runs with the OLD config until you restart it or reboot"
    fi
fi
