#!/usr/bin/env bash
# Docker helper functions

docker_container_running() {
    local name="$1"
    [[ "$(docker inspect --format='{{.State.Status}}' "$name" 2>/dev/null)" == "running" ]]
}

docker_network_create() {
    local name="$1" subnet="$2"
    if docker_network_exists "$name"; then
        log_warn "Docker network '$name' already exists"
        return 0
    fi
    docker network create --driver bridge --subnet "$subnet" "$name"
    log_success "Created Docker network '$name' (subnet: $subnet)"
}

get_puid() {
    local username="$1"
    id -u "$username"
}

get_pgid() {
    local username="$1"
    id -g "$username"
}

generate_traefik_labels() {
    local service="$1" domain="$2" port="$3" crowdsec="${4:-false}"
    local subdomain="${5:-$service}"

    cat <<EOF
      - "traefik.enable=true"
      - "traefik.http.routers.${service}-https.entrypoints=websecure"
      - "traefik.http.routers.${service}-https.rule=Host(\`${subdomain}.${domain}\`)"
      - "traefik.http.routers.${service}-https.tls=true"
      - "traefik.http.routers.${service}-https.tls.certresolver=cloudflare"
      - "traefik.http.routers.${service}-https.tls.domains[0].main=${domain}"
      - "traefik.http.routers.${service}-https.tls.domains[0].sans=*.${domain}"
      - "traefik.http.services.${service}.loadbalancer.server.port=${port}"
EOF
    if [[ "$crowdsec" == "true" ]]; then
        echo "      - \"traefik.http.routers.${service}-https.middlewares=crowdsec@file\""
    fi
}
