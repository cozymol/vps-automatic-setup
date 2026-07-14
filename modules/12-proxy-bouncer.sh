# Module: CrowdSec proxy bouncer configuration

REVERSE_PROXY=$(state_get REVERSE_PROXY)
CS_PROXY_BOUNCER_KEY=$(state_get CS_PROXY_BOUNCER_KEY)
CONTAINER_DIR=$(state_get CONTAINER_DIR "/opt/containers")
FRONTEND_SUBNET=$(state_get FRONTEND_SUBNET)

if [[ -z "$CS_PROXY_BOUNCER_KEY" ]]; then
    log_error "No proxy bouncer key found in state"
    return 1
fi

if [[ "$REVERSE_PROXY" == "traefik" ]]; then
    log_info "Updating Traefik dynamic config with CrowdSec bouncer..."

    cat > "$CONTAINER_DIR/traefik/config/dynamic.yaml" <<EOF
http:
  middlewares:
    crowdsec:
      plugin:
        bouncer:
          enabled: true
          defaultDecisionSeconds: 60
          crowdsecMode: live
          crowdsecAppsecEnabled: false
          crowdsecAppsecHost: crowdsec:7422
          crowdsecAppsecFailureBlock: true
          crowdsecAppsecUnreachableBlock: true
          crowdsecLapiKey: "${CS_PROXY_BOUNCER_KEY}"
          crowdsecLapiHost: crowdsec:8080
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

    log_info "Restarting Traefik to apply bouncer config..."
    docker compose -f "$CONTAINER_DIR/traefik/docker-compose.yaml" restart
    wait_for_container traefik

    state_set PROXY_BOUNCER_CONFIGURED true
    log_success "Traefik CrowdSec bouncer middleware configured"

elif [[ "$REVERSE_PROXY" == "npm" ]]; then
    log_warn "NPM does not natively support CrowdSec bouncer middleware"
    ui_msgbox "NPM Bouncer - Manual Setup" "Nginx Proxy Manager requires manual configuration for CrowdSec integration.\n\nOptions:\n1. Use the OpenResty bouncer (lua plugin)\n2. Add custom nginx config snippets\n3. Rely on firewall bouncer only\n\nBouncer key for manual setup:\n${CS_PROXY_BOUNCER_KEY}\n\nAPI endpoint: http://127.0.0.1:8080\n\nSee: https://docs.crowdsec.net/docs/bouncers/nginx"

    state_set PROXY_BOUNCER_CONFIGURED manual
    log_info "NPM proxy bouncer requires manual configuration"
fi

log_success "Proxy bouncer setup complete"
