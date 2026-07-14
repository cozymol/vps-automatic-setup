# Module: Automatic security updates

if ! ui_yesno "Unattended Upgrades" "Enable automatic security updates (unattended-upgrades)?"; then
    state_set UNATTENDED_UPGRADES false
    log_info "Unattended upgrades skipped"
    return 0
fi

log_info "Installing unattended-upgrades..."
DEBIAN_FRONTEND=noninteractive apt install -y unattended-upgrades apt-listchanges

UPGRADE_LEVEL=$(ui_radiolist "Update Level" "Select update configuration:" \
    "security-only" "Only security updates (recommended)" "ON" \
    "all-updates" "All available updates" "OFF" \
    "security-reboot" "Security + auto-reboot at 04:00" "OFF")

cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
APT::Periodic::Unattended-Upgrade "1";
EOF

if [[ "$UPGRADE_LEVEL" == "all-updates" ]]; then
    log_info "Enabling all updates..."
    sed -i 's|//.*"${distro_id}:${distro_codename}-updates";|        "${distro_id}:${distro_codename}-updates";|' \
        /etc/apt/apt.conf.d/50unattended-upgrades 2>/dev/null || true
elif [[ "$UPGRADE_LEVEL" == "security-reboot" ]]; then
    log_info "Enabling security updates with automatic reboot at 04:00..."
    sed -i 's|//Unattended-Upgrade::Automatic-Reboot "false";|Unattended-Upgrade::Automatic-Reboot "true";|' \
        /etc/apt/apt.conf.d/50unattended-upgrades 2>/dev/null || true
    sed -i 's|//Unattended-Upgrade::Automatic-Reboot-Time "02:00";|Unattended-Upgrade::Automatic-Reboot-Time "04:00";|' \
        /etc/apt/apt.conf.d/50unattended-upgrades 2>/dev/null || true
    # Ensure settings exist even if sed didn't match
    if ! grep -q '^Unattended-Upgrade::Automatic-Reboot "true"' /etc/apt/apt.conf.d/50unattended-upgrades 2>/dev/null; then
        echo 'Unattended-Upgrade::Automatic-Reboot "true";' >> /etc/apt/apt.conf.d/50unattended-upgrades
    fi
    if ! grep -q '^Unattended-Upgrade::Automatic-Reboot-Time "04:00"' /etc/apt/apt.conf.d/50unattended-upgrades 2>/dev/null; then
        echo 'Unattended-Upgrade::Automatic-Reboot-Time "04:00";' >> /etc/apt/apt.conf.d/50unattended-upgrades
    fi
fi

systemctl enable unattended-upgrades
log_success "Unattended upgrades enabled (level: $UPGRADE_LEVEL)"

state_set UNATTENDED_UPGRADES true
