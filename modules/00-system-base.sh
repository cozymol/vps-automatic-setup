# Module: System base update and essentials

log_info "Updating system packages..."
apt update && DEBIAN_FRONTEND=noninteractive apt upgrade -y

log_info "Installing base packages..."
DEBIAN_FRONTEND=noninteractive apt install -y \
    curl wget git gnupg lsb-release ca-certificates \
    apt-transport-https software-properties-common \
    jq whiptail gettext-base htop

state_set SYSTEM_UPDATED true

# Timezone (validate against the system list, otherwise re-prompt)
while true; do
    TIMEZONE=$(ui_inputbox "Timezone" "Enter your timezone:" "Europe/Berlin")
    if timedatectl list-timezones | grep -qx "$TIMEZONE"; then
        break
    fi
    ui_msgbox "Invalid Timezone" "'$TIMEZONE' is not a valid timezone.\nExample: Europe/Berlin"
done
timedatectl set-timezone "$TIMEZONE"
log_success "Timezone set to $TIMEZONE"
state_set TIMEZONE "$TIMEZONE"

# Remove fail2ban if present (CrowdSec replaces it)
if is_installed fail2ban; then
    log_warn "fail2ban detected - removing (replaced by CrowdSec)"
    systemctl stop fail2ban 2>/dev/null || true
    systemctl disable fail2ban 2>/dev/null || true
    apt purge fail2ban -y
    rm -rf /etc/fail2ban /var/lib/fail2ban
    log_success "fail2ban removed"
fi

log_success "System base setup complete"
