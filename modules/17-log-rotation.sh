# Module: Traefik log rotation

CONTAINER_DIR=$(state_get CONTAINER_DIR "/opt/containers")
REVERSE_PROXY=$(state_get REVERSE_PROXY)

if [[ "$REVERSE_PROXY" != "traefik" ]]; then
    log_info "Skipping log rotation (no Traefik)"
    return 0
fi

mkdir -p "$CONTAINER_DIR/traefik/data/logs"

cat > "$CONTAINER_DIR/traefik/data/logs/clear_logs.sh" <<EOF
#!/bin/bash
log_file="${CONTAINER_DIR}/traefik/data/logs/access.log"
if [ -f "\$log_file" ]; then
    truncate -s 0 "\$log_file"
fi
EOF

chmod +x "$CONTAINER_DIR/traefik/data/logs/clear_logs.sh"

# Add weekly cron job (Sunday 3am) without duplicating
(crontab -l 2>/dev/null; echo "0 3 * * 0 ${CONTAINER_DIR}/traefik/data/logs/clear_logs.sh") | sort -u | crontab -

state_set LOG_ROTATION_CONFIGURED true
log_success "Traefik log rotation configured (weekly at 03:00 Sunday)"
