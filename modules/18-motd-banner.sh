# Module: Custom MOTD banner

log_info "Configuring custom MOTD banner..."

# Disable default MOTD scripts
chmod -x /etc/update-motd.d/* 2>/dev/null || true

cat > /etc/update-motd.d/01-custom-banner <<'EOF'
#!/bin/bash

# Colors
C_CYAN='\033[0;36m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[1;33m'
C_BOLD='\033[1m'
C_NC='\033[0m'

IP=$(hostname -I | awk '{print $1}')
HOSTNAME=$(hostname)
OS=$(. /etc/os-release && echo "$PRETTY_NAME")
KERNEL=$(uname -r)
UPTIME=$(uptime -p)
CONTAINERS=$(docker ps -q 2>/dev/null | wc -l)
DISK=$(df -h / | awk 'NR==2 {printf "%s / %s (%s used)", $3, $2, $5}')
# free -m keeps both values in the same unit so the percentage is correct
RAM=$(free -m | awk '/Mem:/ {printf "%d MB / %d MB (%d%% used)", $3, $2, ($3/$2)*100}')
CS_DECISIONS=$(docker exec crowdsec cscli decisions list -o json 2>/dev/null | jq 'length' 2>/dev/null || echo "N/A")
LAST_LOGIN=$(lastlog -u "$(whoami)" 2>/dev/null | tail -1 | awk '{print $4, $5, $6, $7, $8, $9}' || echo "N/A")

echo -e ""
echo -e "${C_CYAN}${C_BOLD}"
echo -e " __     ______  ____  "
echo -e " \\ \\   / /  _ \\/ ___| "
echo -e "  \\ \\ / /| |_) \\___ \\ "
echo -e "   \\ V / |  __/ ___) |"
echo -e "    \\_/  |_|   |____/ "
echo -e "${C_NC}"
echo -e "  ${C_BOLD}${HOSTNAME}${C_NC} (${IP})"
echo -e ""
echo -e "  ${C_GREEN}OS:${C_NC}          ${OS}"
echo -e "  ${C_GREEN}Kernel:${C_NC}      ${KERNEL}"
echo -e "  ${C_GREEN}Uptime:${C_NC}      ${UPTIME}"
echo -e "  ${C_GREEN}Docker:${C_NC}      ${CONTAINERS} containers running"
echo -e "  ${C_GREEN}Disk:${C_NC}        ${DISK}"
echo -e "  ${C_GREEN}RAM:${C_NC}         ${RAM}"
echo -e "  ${C_GREEN}CrowdSec:${C_NC}   ${CS_DECISIONS} active decisions"
echo -e "  ${C_GREEN}Last Login:${C_NC}  ${LAST_LOGIN}"
echo -e ""
EOF

chmod +x /etc/update-motd.d/01-custom-banner

state_set MOTD_CONFIGURED true
log_success "Custom MOTD banner configured"
