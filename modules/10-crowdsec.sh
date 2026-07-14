# Module: CrowdSec installation and configuration

REVERSE_PROXY=$(state_get REVERSE_PROXY)
CONTAINER_DIR=$(state_get CONTAINER_DIR "/opt/containers")
FRONTEND_NETWORK=$(state_get FRONTEND_NETWORK)
FRONTEND_SUBNET=$(state_get FRONTEND_SUBNET)

mkdir -p "$CONTAINER_DIR/crowdsec/config/notifications"
mkdir -p "$CONTAINER_DIR/crowdsec/data"

# Generate acquis.yaml
cat > "$CONTAINER_DIR/crowdsec/config/acquis.yaml" <<EOF
---
source: file
filenames:
  - /var/log/auth.log
  - /var/log/syslog
labels:
  type: syslog
EOF

if [[ "$REVERSE_PROXY" == "traefik" ]]; then
    cat >> "$CONTAINER_DIR/crowdsec/config/acquis.yaml" <<EOF
---
source: file
filenames:
  - /var/traefik/logs/*.log
labels:
  type: traefik
EOF
elif [[ "$REVERSE_PROXY" == "npm" ]]; then
    cat >> "$CONTAINER_DIR/crowdsec/config/acquis.yaml" <<EOF
---
source: file
filenames:
  - /var/log/npm/*.log
labels:
  type: nginx
EOF
fi

# Override via config.yaml.local - the container entrypoint only populates
# /etc/crowdsec with its full default config when config.yaml does NOT exist,
# so we must never pre-create config.yaml itself (a minimal one lacks
# config_paths/db_config/etc. and sends the container into a crash loop).
cat > "$CONTAINER_DIR/crowdsec/config/config.yaml.local" <<EOF
api:
  server:
    listen_uri: 0.0.0.0:8080
    trusted_ips:
      - 127.0.0.1
      - ::1
$([[ -n "$FRONTEND_SUBNET" ]] && echo "      - ${FRONTEND_SUBNET}")
      - 10.0.0.0/8
      - 172.16.0.0/12
EOF

# Generate docker-compose.yaml
if [[ "$REVERSE_PROXY" == "traefik" ]]; then
    COLLECTIONS="crowdsecurity/traefik crowdsecurity/http-cve crowdsecurity/base-http-scenarios crowdsecurity/linux"
    cat > "$CONTAINER_DIR/crowdsec/docker-compose.yaml" <<EOF
services:
  crowdsec:
    image: crowdsecurity/crowdsec:latest
    container_name: crowdsec
    restart: unless-stopped
    ports:
      - "127.0.0.1:9876:8080"
    networks:
      - frontend
    environment:
      - COLLECTIONS=${COLLECTIONS}
    volumes:
      - ./config:/etc/crowdsec
      - ./data:/var/lib/crowdsec/data
      - /var/log:/var/log:ro
      - ${CONTAINER_DIR}/traefik/data/logs:/var/traefik/logs:ro

networks:
  frontend:
    external: true
    name: ${FRONTEND_NETWORK}
EOF
elif [[ "$REVERSE_PROXY" == "npm" ]]; then
    COLLECTIONS="crowdsecurity/nginx crowdsecurity/sshd crowdsecurity/http-cve crowdsecurity/base-http-scenarios crowdsecurity/linux"
    cat > "$CONTAINER_DIR/crowdsec/docker-compose.yaml" <<EOF
services:
  crowdsec:
    image: crowdsecurity/crowdsec:latest
    container_name: crowdsec
    restart: unless-stopped
    network_mode: host
    environment:
      - COLLECTIONS=${COLLECTIONS}
    volumes:
      - ./config:/etc/crowdsec
      - ./data:/var/lib/crowdsec/data
      - /var/log:/var/log:ro
      - ${CONTAINER_DIR}/npm/data/logs:/var/log/npm:ro
EOF
fi

log_info "Starting CrowdSec..."
docker compose -f "$CONTAINER_DIR/crowdsec/docker-compose.yaml" up -d
wait_for_container crowdsec

log_info "Waiting for CrowdSec to initialize..."
sleep 10

log_info "Installing collections..."
docker exec crowdsec cscli hub update
IFS=' ' read -ra COLL_ARRAY <<< "$COLLECTIONS"
for coll in "${COLL_ARRAY[@]}"; do
    docker exec crowdsec cscli collections install "$coll" --force
    log_info "Installed collection: $coll"
done

# Interactive enrollment
ui_msgbox "CrowdSec Console" "To enroll this instance with the CrowdSec Console:\n\n1. Go to https://console.crowdsec.net\n2. Create an account or log in\n3. Click 'Enroll' and copy the enrollment key\n\nYou will be prompted for the key next."

ENROLL_KEY=$(ui_inputbox "CrowdSec Enrollment" "Paste your CrowdSec enrollment key:" "")
if [[ -n "$ENROLL_KEY" ]]; then
    if docker exec crowdsec cscli console enroll -e context "$ENROLL_KEY"; then
        log_success "CrowdSec enrolled (accept in console dashboard)"
    else
        log_warn "Enrollment failed - you can enroll later with: docker exec crowdsec cscli console enroll -e context <KEY>"
    fi
else
    log_warn "Enrollment skipped - you can enroll later manually"
fi

# Generate bouncer keys (delete first so re-runs get fresh keys instead of failing)
log_info "Generating bouncer API keys..."
docker exec crowdsec cscli bouncers delete firewall-bouncer &>/dev/null || true
docker exec crowdsec cscli bouncers delete proxy-bouncer &>/dev/null || true
CS_FW_KEY=$(docker exec crowdsec cscli bouncers add firewall-bouncer -o raw)
CS_PROXY_KEY=$(docker exec crowdsec cscli bouncers add proxy-bouncer -o raw)

state_set CS_FW_BOUNCER_KEY "$CS_FW_KEY"
state_set CS_PROXY_BOUNCER_KEY "$CS_PROXY_KEY"
state_set CROWDSEC_INSTALLED true

log_success "CrowdSec installed and configured (bouncer keys stored in state file)"
