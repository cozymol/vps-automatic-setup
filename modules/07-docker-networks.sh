# Module: Docker network creation

NETWORKS_INPUT=$(ui_inputbox "Docker Networks" "Docker networks to create (comma-separated):" "frontend")

CREATED_NETWORKS=""
FIRST_NETWORK=""
FIRST_SUBNET=""

IFS=',' read -ra NETWORK_LIST <<< "$NETWORKS_INPUT"
for NET in "${NETWORK_LIST[@]}"; do
    NET=$(echo "$NET" | xargs)
    [[ -z "$NET" ]] && continue

    if docker_network_exists "$NET"; then
        log_warn "Network '$NET' already exists, skipping"
        SUBNET=$(get_network_subnet "$NET")
    else
        SUBNET=$(next_available_subnet)
        docker network create --driver bridge --subnet "$SUBNET" "$NET"
        log_success "Created network '$NET' with subnet $SUBNET"
    fi

    if [[ -z "$FIRST_NETWORK" ]]; then
        FIRST_NETWORK="$NET"
        FIRST_SUBNET="$SUBNET"
    fi

    if [[ -n "$CREATED_NETWORKS" ]]; then
        CREATED_NETWORKS="${CREATED_NETWORKS},${NET}"
    else
        CREATED_NETWORKS="$NET"
    fi
done

state_set DOCKER_NETWORKS "$CREATED_NETWORKS"
state_set FRONTEND_NETWORK "$FIRST_NETWORK"
state_set FRONTEND_SUBNET "$FIRST_SUBNET"

log_success "Docker networks configured: $CREATED_NETWORKS"
