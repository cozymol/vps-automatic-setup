# Module: Optional container deployment

REVERSE_PROXY=$(state_get REVERSE_PROXY)
DOMAIN=$(state_get DOMAIN)
CONTAINER_DIR=$(state_get CONTAINER_DIR)
FRONTEND_NETWORK=$(state_get FRONTEND_NETWORK)
SETUP_USER=$(state_get SETUP_USER)
PUID=$(get_puid "$SETUP_USER")
PGID=$(get_pgid "$SETUP_USER")
DATA_DIR=$(state_get DATA_DIR "/DATA")
TZ=$(state_get TIMEZONE "Europe/Berlin")

mkdir -p "$DATA_DIR"

SELECTED=$(ui_checklist "Container Selection" "Select containers to deploy:" \
    "heimdall" "Dashboard" "OFF" \
    "portainer" "Container Management" "OFF" \
    "dozzle" "Docker Log Viewer" "OFF" \
    "watchtower" "Auto-update containers" "OFF" \
    "adguard" "AdGuard Home DNS" "OFF" \
    "jellyfin" "Media Server" "OFF" \
    "radarr" "Movie Management" "OFF" \
    "sonarr" "TV Show Management" "OFF" \
    "sabnzbd" "Usenet Downloader" "OFF" \
    "qbittorrent" "Torrent Client" "OFF" \
    "searxng" "Private Search Engine" "OFF" \
    "filebrowser" "File Manager" "OFF" \
    "resilio" "File Sync" "OFF" \
    "forgejo" "Git Server" "OFF" \
    "linkwarden" "Bookmark Manager" "OFF" \
    "nextcloud" "Cloud Storage" "OFF" \
    "open-notebook" "Notebook App" "OFF")

if [[ -z "$SELECTED" ]]; then
    log_info "No containers selected"
    return 0
fi

deploy_container() {
    local name="$1"
    log_info "Deploying ${name}..."
    mkdir -p "$CONTAINER_DIR/$name"
    docker compose -f "$CONTAINER_DIR/$name/docker-compose.yaml" up -d
    log_success "Container ${name} deployed"
}

# Helper: generate labels or port mapping depending on proxy type
# Usage: get_network_config <service> <port> [subdomain] [crowdsec]
get_labels_block() {
    local service="$1" port="$2" subdomain="${3:-$1}" crowdsec="${4:-false}"
    if [[ "$REVERSE_PROXY" == "traefik" ]]; then
        generate_traefik_labels "$service" "$DOMAIN" "$port" "$crowdsec" "$subdomain"
    fi
}

get_ports_block() {
    local port="$1"
    if [[ "$REVERSE_PROXY" == "npm" ]]; then
        echo "    ports:"
        echo "      - \"127.0.0.1:${port}:${port}\""
    fi
}

get_networks_block() {
    if [[ "$REVERSE_PROXY" == "traefik" ]]; then
        cat <<EOF
    networks:
      - frontend

networks:
  frontend:
    external: true
    name: ${FRONTEND_NETWORK}
EOF
    fi
}

# Process each selected container
for item in $SELECTED; do
    # Strip quotes from whiptail output
    name=$(echo "$item" | tr -d '"')

    case "$name" in
        heimdall)
            cat > "$CONTAINER_DIR/heimdall/docker-compose.yaml" <<EOF
services:
  heimdall:
    image: ghcr.io/linuxserver/heimdall:latest
    container_name: heimdall
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
$(get_ports_block 80)
    labels:
$(get_labels_block heimdall 80 home)
$(get_networks_block)
EOF
            deploy_container heimdall
            ;;

        portainer)
            cat > "$CONTAINER_DIR/portainer/docker-compose.yaml" <<EOF
services:
  portainer:
    image: portainer/portainer-ce:latest
    container_name: portainer
    restart: unless-stopped
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ./data:/data
$(get_ports_block 9000)
    labels:
$(get_labels_block portainer 9000)
$(get_networks_block)
EOF
            deploy_container portainer
            ;;

        dozzle)
            cat > "$CONTAINER_DIR/dozzle/docker-compose.yaml" <<EOF
services:
  dozzle:
    image: amir20/dozzle:latest
    container_name: dozzle
    restart: unless-stopped
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
$(get_ports_block 8080)
    labels:
$(get_labels_block dozzle 8080)
$(get_networks_block)
EOF
            deploy_container dozzle
            ;;

        watchtower)
            cat > "$CONTAINER_DIR/watchtower/docker-compose.yaml" <<EOF
services:
  watchtower:
    image: containrrr/watchtower:latest
    container_name: watchtower
    restart: always
    environment:
      - WATCHTOWER_CLEANUP=true
      - WATCHTOWER_SCHEDULE=0 4 * * *
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
EOF
            deploy_container watchtower
            ;;

        adguard)
            cat > "$CONTAINER_DIR/adguard/docker-compose.yaml" <<EOF
services:
  adguard:
    image: adguard/adguardhome:latest
    container_name: adguard
    restart: unless-stopped
    ports:
      - "53:53/tcp"
      - "53:53/udp"
$(if [[ "$REVERSE_PROXY" == "npm" ]]; then echo '      - "127.0.0.1:3000:3000"'; fi)
    volumes:
      - ./work:/opt/adguardhome/work
      - ./conf:/opt/adguardhome/conf
    labels:
$(get_labels_block adguard 3000)
$(get_networks_block)
EOF
            deploy_container adguard
            ;;

        jellyfin)
            mkdir -p "$DATA_DIR"
            cat > "$CONTAINER_DIR/jellyfin/docker-compose.yaml" <<EOF
services:
  jellyfin:
    image: lscr.io/linuxserver/jellyfin:latest
    container_name: jellyfin
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/media
$(get_ports_block 8096)
    labels:
$(get_labels_block jellyfin 8096 jellyfin true)
$(get_networks_block)
EOF
            deploy_container jellyfin
            ;;

        radarr)
            cat > "$CONTAINER_DIR/radarr/docker-compose.yaml" <<EOF
services:
  radarr:
    image: lscr.io/linuxserver/radarr:latest
    container_name: radarr
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/data
$(get_ports_block 7878)
    labels:
$(get_labels_block radarr 7878)
$(get_networks_block)
EOF
            deploy_container radarr
            ;;

        sonarr)
            cat > "$CONTAINER_DIR/sonarr/docker-compose.yaml" <<EOF
services:
  sonarr:
    image: lscr.io/linuxserver/sonarr:latest
    container_name: sonarr
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/data
$(get_ports_block 8989)
    labels:
$(get_labels_block sonarr 8989)
$(get_networks_block)
EOF
            deploy_container sonarr
            ;;

        sabnzbd)
            cat > "$CONTAINER_DIR/sabnzbd/docker-compose.yaml" <<EOF
services:
  sabnzbd:
    image: lscr.io/linuxserver/sabnzbd:latest
    container_name: sabnzbd
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/data
$(get_ports_block 8080)
    labels:
$(get_labels_block sabnzbd 8080 download)
$(get_networks_block)
EOF
            deploy_container sabnzbd
            ;;

        qbittorrent)
            cat > "$CONTAINER_DIR/qbittorrent/docker-compose.yaml" <<EOF
services:
  qbittorrent:
    image: lscr.io/linuxserver/qbittorrent:latest
    container_name: qbittorrent
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/downloads
$(get_ports_block 8080)
    labels:
$(get_labels_block qbittorrent 8080)
$(get_networks_block)
EOF
            deploy_container qbittorrent
            ;;

        searxng)
            VPN_KEY=$(ui_inputbox "Gluetun VPN" "Enter your WireGuard private key for VPN:" "")
            VPN_COUNTRY=$(ui_inputbox "Gluetun VPN" "Enter VPN server country (e.g. Netherlands):" "Netherlands")

            cat > "$CONTAINER_DIR/searxng/docker-compose.yaml" <<EOF
services:
  gluetun:
    image: qmcgaw/gluetun:latest
    container_name: gluetun
    restart: unless-stopped
    cap_add:
      - NET_ADMIN
    environment:
      - VPN_SERVICE_PROVIDER=custom
      - VPN_TYPE=wireguard
      - WIREGUARD_PRIVATE_KEY=${VPN_KEY}
      - SERVER_COUNTRIES=${VPN_COUNTRY}
    labels:
$(get_labels_block searxng 8080 search true)
$(if [[ "$REVERSE_PROXY" == "npm" ]]; then
cat <<PORTS
    ports:
      - "127.0.0.1:8080:8080"
PORTS
fi)
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

  searxng:
    image: searxng/searxng:latest
    container_name: searxng
    restart: unless-stopped
    network_mode: "service:gluetun"
    environment:
      - SEARXNG_BASE_URL=https://search.${DOMAIN}
    volumes:
      - ./data:/etc/searxng
    depends_on:
      - gluetun

$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
networks:
  frontend:
    external: true
    name: ${FRONTEND_NETWORK}
NET
fi)
EOF
            deploy_container searxng
            ;;

        filebrowser)
            cat > "$CONTAINER_DIR/filebrowser/docker-compose.yaml" <<EOF
services:
  filebrowser:
    image: filebrowser/filebrowser:latest
    container_name: filebrowser
    restart: unless-stopped
    volumes:
      - ${DATA_DIR}:/srv
      - ./data:/config
$(get_ports_block 80)
    labels:
$(get_labels_block filebrowser 80)
$(get_networks_block)
EOF
            deploy_container filebrowser
            ;;

        resilio)
            cat > "$CONTAINER_DIR/resilio/docker-compose.yaml" <<EOF
services:
  resilio:
    image: linuxserver/resilio-sync:latest
    container_name: resilio
    restart: unless-stopped
    environment:
      - PUID=${PUID}
      - PGID=${PGID}
      - TZ=${TZ}
    volumes:
      - ./data:/config
      - ${DATA_DIR}:/sync
$(get_ports_block 8888)
    labels:
$(get_labels_block resilio 8888)
$(get_networks_block)
EOF
            deploy_container resilio
            ;;

        forgejo)
            cat > "$CONTAINER_DIR/forgejo/docker-compose.yaml" <<EOF
services:
  forgejo:
    image: codeberg.org/forgejo/forgejo:latest
    container_name: forgejo
    restart: unless-stopped
    environment:
      - USER_UID=${PUID}
      - USER_GID=${PGID}
    volumes:
      - ./data:/data
$(get_ports_block 3000)
    labels:
$(get_labels_block forgejo 3000 git)
$(get_networks_block)
EOF
            deploy_container forgejo
            ;;

        linkwarden)
            NEXTAUTH_SECRET=$(openssl rand -hex 32)
            cat > "$CONTAINER_DIR/linkwarden/docker-compose.yaml" <<EOF
services:
  linkwarden-db:
    image: postgres:17
    container_name: linkwarden-db
    restart: unless-stopped
    environment:
      - POSTGRES_PASSWORD=linkwarden
      - POSTGRES_DB=linkwarden
    volumes:
      - ./db-data:/var/lib/postgresql/data
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

  linkwarden:
    image: ghcr.io/linkwarden/linkwarden:latest
    container_name: linkwarden
    restart: unless-stopped
    environment:
      - DATABASE_URL=postgresql://postgres:linkwarden@linkwarden-db:5432/linkwarden
      - NEXTAUTH_SECRET=${NEXTAUTH_SECRET}
      - NEXTAUTH_URL=https://links.${DOMAIN}
    depends_on:
      - linkwarden-db
$(get_ports_block 3000)
    labels:
$(get_labels_block linkwarden 3000 links)
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
networks:
  frontend:
    external: true
    name: ${FRONTEND_NETWORK}
NET
fi)
EOF
            deploy_container linkwarden
            ;;

        nextcloud)
            NC_DB_PASS=$(openssl rand -hex 16)
            cat > "$CONTAINER_DIR/nextcloud/docker-compose.yaml" <<EOF
services:
  nextcloud-db:
    image: postgres:16-alpine
    container_name: nextcloud-db
    restart: unless-stopped
    environment:
      - POSTGRES_PASSWORD=${NC_DB_PASS}
      - POSTGRES_DB=nextcloud
      - POSTGRES_USER=nextcloud
    volumes:
      - ./db-data:/var/lib/postgresql/data
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

  nextcloud-redis:
    image: redis:alpine
    container_name: nextcloud-redis
    restart: unless-stopped
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

  nextcloud:
    image: nextcloud:apache
    container_name: nextcloud
    restart: unless-stopped
    environment:
      - POSTGRES_HOST=nextcloud-db
      - POSTGRES_DB=nextcloud
      - POSTGRES_USER=nextcloud
      - POSTGRES_PASSWORD=${NC_DB_PASS}
      - REDIS_HOST=nextcloud-redis
    volumes:
      - ./data:/var/www/html
    depends_on:
      - nextcloud-db
      - nextcloud-redis
$(get_ports_block 80)
    labels:
$(get_labels_block nextcloud 80 cloud)
$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
    networks:
      - frontend
NET
fi)

$(if [[ "$REVERSE_PROXY" == "traefik" ]]; then
cat <<NET
networks:
  frontend:
    external: true
    name: ${FRONTEND_NETWORK}
NET
fi)
EOF
            deploy_container nextcloud
            ;;

        open-notebook)
            cat > "$CONTAINER_DIR/open-notebook/docker-compose.yaml" <<EOF
services:
  open-notebook:
    image: open-notebook:latest
    container_name: open-notebook
    restart: unless-stopped
$(get_ports_block 8080)
    labels:
$(get_labels_block open-notebook 8080)
$(get_networks_block)
EOF
            deploy_container open-notebook
            ;;
    esac
done

# Save list of installed containers
INSTALLED_LIST=$(echo "$SELECTED" | tr -d '"')
state_set CONTAINERS_INSTALLED "$INSTALLED_LIST"
log_success "All selected containers deployed"
