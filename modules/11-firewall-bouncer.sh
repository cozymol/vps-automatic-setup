# Module: CrowdSec firewall bouncer installation

CS_FW_BOUNCER_KEY=$(state_get CS_FW_BOUNCER_KEY)
REVERSE_PROXY=$(state_get REVERSE_PROXY)

if [[ -z "$CS_FW_BOUNCER_KEY" ]]; then
    log_error "No firewall bouncer key found in state"
    return 1
fi

log_info "Adding CrowdSec repository..."
curl -s https://packagecloud.io/install/repositories/crowdsec/crowdsec/script.deb.sh | bash

log_info "Installing crowdsec-firewall-bouncer-iptables..."
DEBIAN_FRONTEND=noninteractive apt install -y crowdsec-firewall-bouncer-iptables

# Determine API URL based on proxy type
if [[ "$REVERSE_PROXY" == "traefik" ]]; then
    API_URL="http://127.0.0.1:9876"
else
    API_URL="http://127.0.0.1:8080"
fi

log_info "Configuring firewall bouncer..."
backup_file /etc/crowdsec/bouncers/crowdsec-firewall-bouncer.yaml

cat > /etc/crowdsec/bouncers/crowdsec-firewall-bouncer.yaml <<EOF
mode: iptables
update_frequency: 10s
api_url: ${API_URL}
api_key: ${CS_FW_BOUNCER_KEY}
deny_action: DROP
deny_log: false
# iptables can only enforce bans (captcha is a proxy-level remediation)
supported_decisions_types:
  - ban
blacklists_ipv4: crowdsec-blacklists
blacklists_ipv6: crowdsec6-blacklists
iptables_chains:
  - INPUT
  - FORWARD
EOF

systemctl enable --now crowdsec-firewall-bouncer

if systemctl is-active --quiet crowdsec-firewall-bouncer; then
    log_success "Firewall bouncer is active"
else
    log_error "Firewall bouncer failed to start"
    systemctl status crowdsec-firewall-bouncer --no-pager || true
    return 1
fi

state_set FW_BOUNCER_INSTALLED true
log_success "CrowdSec firewall bouncer installed and running"
