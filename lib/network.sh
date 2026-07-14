#!/usr/bin/env bash
# Network helper functions

next_available_subnet() {
    local existing
    existing=$(docker network ls -q 2>/dev/null | xargs -I{} docker network inspect {} 2>/dev/null \
        | grep -oP '"Subnet":\s*"\K[^"]+' \
        | grep '^172\.' | sort -t. -k2 -n || true)

    local i
    for i in $(seq 18 31); do
        if ! echo "$existing" | grep -q "^172\.${i}\."; then
            echo "172.${i}.0.0/16"
            return 0
        fi
    done
    log_error "No available /16 subnet in 172.18-31.x range"
    return 1
}

get_subnet_base() {
    local subnet="$1"
    echo "$subnet" | cut -d'/' -f1 | sed 's/\.[0-9]*$//'
}

get_static_high_ip() {
    local subnet="$1"
    local base
    base=$(echo "$subnet" | cut -d'/' -f1 | sed 's/\.[0-9]*\.[0-9]*$//')
    echo "${base}.0.254"
}

get_network_subnet() {
    local network_name="$1"
    docker network inspect "$network_name" --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}' 2>/dev/null
}

docker_network_exists() {
    docker network inspect "$1" &>/dev/null
}

get_cloudflare_ips() {
    local cf_ips
    cf_ips=$(curl -sSf "https://api.cloudflare.com/client/v4/ips" 2>/dev/null | \
        jq -r '.result.ipv4_cidrs[]?, .result.ipv6_cidrs[]?' 2>/dev/null || true)

    if [[ -z "$cf_ips" ]]; then
        # Fallback hardcoded list (as of 2025)
        cf_ips="103.21.244.0/22
103.22.200.0/22
103.31.4.0/22
104.16.0.0/13
104.24.0.0/14
108.162.192.0/18
131.0.72.0/22
141.101.64.0/18
162.158.0.0/15
172.64.0.0/13
173.245.48.0/20
188.114.96.0/20
190.93.240.0/20
197.234.240.0/22
198.41.128.0/17
2400:cb00::/32
2606:4700::/32
2803:f800::/32
2405:b500::/32
2405:8100::/32
2a06:98c0::/29
2c0f:f248::/32"
    fi
    echo "$cf_ips"
}

format_cloudflare_ips_yaml() {
    local indent="${1:-        }"
    local ips
    ips=$(get_cloudflare_ips)
    while IFS= read -r ip; do
        [[ -n "$ip" ]] && echo "${indent}- ${ip}"
    done <<< "$ips"
}
