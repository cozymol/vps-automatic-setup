# Module: Reverse proxy setup (Traefik or NPM)

CONTAINER_DIR=$(state_get CONTAINER_DIR "/opt/containers")
FRONTEND_NETWORK=$(state_get FRONTEND_NETWORK)
FRONTEND_SUBNET=$(state_get FRONTEND_SUBNET)

PROXY_CHOICE=$(ui_radiolist "Reverse Proxy" "Select your reverse proxy:" \
    "traefik" "Traefik with auto SSL (recommended)" "ON" \
    "npm" "Nginx Proxy Manager" "OFF")

DOMAIN=$(ui_inputbox "Domain" "Enter your base domain (e.g. molcloud.de):" "")

if [[ "$PROXY_CHOICE" == "traefik" ]]; then
    CF_TOKEN=$(ui_inputbox "Cloudflare API Token" "Enter your Cloudflare DNS API Token:" "")
    CF_EMAIL=$(ui_inputbox "Cloudflare Email" "Enter your Cloudflare email (for Let's Encrypt):" "")

    TRAEFIK_IP=$(get_static_high_ip "$FRONTEND_SUBNET")

    mkdir -p "$CONTAINER_DIR/traefik/config"
    mkdir -p "$CONTAINER_DIR/traefik/data/logs"
    mkdir -p "$CONTAINER_DIR/traefik/data/certs"
    chown -R root:allusers "$CONTAINER_DIR/traefik"
    chmod -R 2770 "$CONTAINER_DIR/traefik"
    touch "$CONTAINER_DIR/traefik/data/certs/acme.json"
    chmod 600 "$CONTAINER_DIR/traefik/data/certs/acme.json"

    cat > "$CONTAINER_DIR/traefik/.env" <<EOF
CF_DNS_API_TOKEN=${CF_TOKEN}
EOF
    chmod 600 "$CONTAINER_DIR/traefik/.env"

    cat > "$CONTAINER_DIR/traefik/docker-compose.yaml" <<EOF
services:
  traefik:
    image: traefik:latest
    container_name: traefik
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    environment:
      # Interpolated by docker compose from the .env file next to this compose file
      - CF_DNS_API_TOKEN=\${CF_DNS_API_TOKEN}
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - ./traefik.yaml:/etc/traefik/traefik.yaml:ro
      - ./config/dynamic.yaml:/etc/traefik/dynamic.yaml:ro
      - ./data/certs:/var/traefik/certs:rw
      - ./data/logs:/var/traefik/logs:rw
    labels:
      - "traefik.enable=true"
      - "traefik.http.routers.traefik-dashboard.rule=Host(\`traefik.${DOMAIN}\`)"
      - "traefik.http.routers.traefik-dashboard.entrypoints=websecure"
      - "traefik.http.routers.traefik-dashboard.tls=true"
      - "traefik.http.routers.traefik-dashboard.tls.certresolver=cloudflare"
      - "traefik.http.routers.traefik-dashboard.tls.domains[0].main=${DOMAIN}"
      - "traefik.http.routers.traefik-dashboard.tls.domains[0].sans=*.${DOMAIN}"
      - "traefik.http.routers.traefik-dashboard.service=api@internal"
      - "traefik.http.routers.traefik-dashboard.middlewares=crowdsec@file"
    networks:
      ${FRONTEND_NETWORK}:
        ipv4_address: ${TRAEFIK_IP}

networks:
  ${FRONTEND_NETWORK}:
    external: true
EOF

    # Fetch Cloudflare IPs for trusted proxy headers
    CF_IPS_YAML=$(format_cloudflare_ips_yaml "        ")

    cat > "$CONTAINER_DIR/traefik/traefik.yaml" <<EOF
global:
  checkNewVersion: false
  sendAnonymousUsage: false

log:
  level: INFO

accessLog:
  filePath: "/var/traefik/logs/access.log"
  format: json
  filters:
    statusCodes:
      - "200-299"
      - "400-599"
  bufferingSize: 0
  fields:
    headers:
      defaultMode: drop
      names:
        User-Agent: keep

api:
  dashboard: true
  insecure: true

entryPoints:
  web:
    address: ":80"
    forwardedHeaders:
      trustedIPs: &trustedIps
${CF_IPS_YAML}
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
  websecure:
    address: ":443"
    forwardedHeaders:
      trustedIPs: *trustedIps

certificatesResolvers:
  cloudflare:
    acme:
      email: "${CF_EMAIL}"
      storage: /var/traefik/certs/acme.json
      caServer: "https://acme-v02.api.letsencrypt.org/directory"
      keyType: EC256
      dnsChallenge:
        provider: cloudflare
        resolvers:
          - "1.1.1.1:53"
          - "8.8.8.8:53"

providers:
  docker:
    endpoint: "unix:///var/run/docker.sock"
    exposedByDefault: false
  file:
    filename: /etc/traefik/dynamic.yaml
    watch: true

experimental:
  plugins:
    bouncer:
      moduleName: github.com/maxlerebourg/crowdsec-bouncer-traefik-plugin
      version: v1.6.0
EOF

    cat > "$CONTAINER_DIR/traefik/config/dynamic.yaml" <<EOF
http:
  middlewares:
    crowdsec:
      plugin:
        bouncer:
          enabled: false
          defaultDecisionSeconds: 60
          crowdsecMode: live
          crowdsecAppsecEnabled: false
          crowdsecLapiHost: crowdsec:8080
          crowdsecLapiKey: "PLACEHOLDER_WILL_BE_SET_BY_MODULE_12"
          crowdsecLapiScheme: http
          crowdsecLapiTLSInsecureVerify: false
          forwardedHeadersTrustedIPs:
            - 10.0.0.0/8
            - ${FRONTEND_SUBNET}
            - 192.168.0.0/16
          clientTrustedIPs:
            - 10.0.0.0/8
            - ${FRONTEND_SUBNET}
            - 192.168.0.0/16
EOF

    log_info "Starting Traefik..."
    docker compose -f "$CONTAINER_DIR/traefik/docker-compose.yaml" up -d
    wait_for_container traefik
    log_success "Traefik is running at $TRAEFIK_IP"

    state_set REVERSE_PROXY traefik
    state_set DOMAIN "$DOMAIN"
    state_set CF_TOKEN "$CF_TOKEN"
    state_set CF_EMAIL "$CF_EMAIL"
    state_set TRAEFIK_IP "$TRAEFIK_IP"

elif [[ "$PROXY_CHOICE" == "npm" ]]; then
    mkdir -p "$CONTAINER_DIR/npm"

    cat > "$CONTAINER_DIR/npm/docker-compose.yaml" <<EOF
services:
  npm:
    image: jc21/nginx-proxy-manager:latest
    container_name: npm
    restart: unless-stopped
    network_mode: host
    volumes:
      - ./data:/data
      - ./letsencrypt:/etc/letsencrypt
EOF

    log_info "Starting Nginx Proxy Manager..."
    docker compose -f "$CONTAINER_DIR/npm/docker-compose.yaml" up -d
    wait_for_container npm

    ui_msgbox "NPM Credentials" "Nginx Proxy Manager is running.\n\nAdmin UI: http://<server-ip>:81\nEmail: admin@example.com\nPassword: changeme\n\nPlease change these immediately!"

    state_set REVERSE_PROXY npm
    state_set DOMAIN "$DOMAIN"
fi

log_success "Reverse proxy ($PROXY_CHOICE) setup complete"
