# Module: Discord notifications for CrowdSec

if ! ui_yesno "Discord Notifications" "Setup Discord notifications for CrowdSec?"; then
    state_set DISCORD_CONFIGURED false
    log_info "Discord notifications skipped"
    return 0
fi

DISCORD_WEBHOOK=$(ui_inputbox "Discord Webhook" "Enter your Discord webhook URL:" "")
if [[ -z "$DISCORD_WEBHOOK" ]]; then
    log_warn "No webhook URL provided, skipping"
    state_set DISCORD_CONFIGURED false
    return 0
fi

CONTAINER_DIR=$(state_get CONTAINER_DIR "/opt/containers")

mkdir -p "$CONTAINER_DIR/crowdsec/config/notifications"

cat > "$CONTAINER_DIR/crowdsec/config/notifications/discord.yaml" <<EOF
type: http
name: discord
log_level: info
format: |
  {
    "content": "\`\`\`\n{{range . -}}{{\$alert := . -}}{{range .Decisions -}}- {{.Value}} will get **{{.Type}}** for the next '{{.Duration}}' for triggering '{{.Scenario}}'\n{{end -}}{{end -}}\n\`\`\`"
  }
url: ${DISCORD_WEBHOOK}
method: POST
headers:
  Content-Type: application/json
EOF

cat > "$CONTAINER_DIR/crowdsec/config/profiles.yaml" <<'EOF'
name: default_ip_remediation
filters:
  - Alert.Remediation == true && Alert.GetScope() == "Ip"
decisions:
  - type: ban
duration_expr: "Sprintf('%dh', (GetDecisionsCount(Alert.GetValue()) + 1) * 4)"
on_success: break
notifications:
  - discord
---
name: default_range_remediation
filters:
  - Alert.Remediation == true && Alert.GetScope() == "Range"
decisions:
  - type: ban
duration_expr: "Sprintf('%dh', (GetDecisionsCount(Alert.GetValue()) + 1) * 4)"
on_success: break
notifications:
  - discord
EOF

log_info "Restarting CrowdSec to apply notification config..."
docker compose -f "$CONTAINER_DIR/crowdsec/docker-compose.yaml" restart

log_info "Waiting for CrowdSec to initialize..."
sleep 5

log_info "Testing Discord notification..."
if docker exec crowdsec cscli notifications test discord; then
    log_success "Discord notification test sent successfully"
else
    log_warn "Discord notification test failed - check webhook URL and config"
fi

state_set DISCORD_CONFIGURED true
state_set DISCORD_WEBHOOK "$DISCORD_WEBHOOK"
log_success "Discord notifications configured"
