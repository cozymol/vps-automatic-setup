# Module: Swap file setup

RAM_MB=$(get_total_ram_mb)
log_info "Detected RAM: ${RAM_MB}MB"

# Suggest swap size based on available RAM
if (( RAM_MB < 4096 )); then
    SUGGESTED="2G"
elif (( RAM_MB <= 8192 )); then
    SUGGESTED="4G"
else
    SUGGESTED="none"
fi

if [[ "$SUGGESTED" == "none" ]]; then
    log_info "System has ${RAM_MB}MB RAM - swap likely not needed"
fi

if ui_yesno "Swap Setup" "RAM: ${RAM_MB}MB. Suggested swap: ${SUGGESTED}\n\nSetup a swap file?"; then
    SWAP_SIZE=$(ui_inputbox "Swap Size" "Enter swap size (e.g. 2G, 4G):" "$SUGGESTED")

    if [[ -f /swapfile ]]; then
        log_warn "/swapfile already exists, skipping creation"
    else
        log_info "Creating ${SWAP_SIZE} swap file..."
        fallocate -l "$SWAP_SIZE" /swapfile
        chmod 600 /swapfile
        mkswap /swapfile
        swapon /swapfile
        log_success "Swap file created and activated"

        # Persist in fstab
        if ! grep -q "/swapfile" /etc/fstab; then
            echo "/swapfile none swap sw 0 0" >> /etc/fstab
            log_info "Added swap entry to /etc/fstab"
        fi
    fi

    state_set SWAP_CONFIGURED true
else
    log_info "Swap setup skipped"
    state_set SWAP_CONFIGURED false
fi
