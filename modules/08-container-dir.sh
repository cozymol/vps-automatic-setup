# Module: Container and data directory setup

SETUP_USER=$(state_get SETUP_USER)

CONTAINER_DIR=$(ui_inputbox "Container Directory" "Path for container configurations:" "/opt/containers")
DATA_DIR=$(ui_inputbox "Data Directory" "Path for persistent data storage:" "/DATA")

mkdir -p "$CONTAINER_DIR"
chown root:allusers "$CONTAINER_DIR"
chmod 2770 "$CONTAINER_DIR"
log_success "Container dir created: $CONTAINER_DIR"

mkdir -p "$DATA_DIR"
chown "$SETUP_USER:allusers" "$DATA_DIR"
chmod 775 "$DATA_DIR"
log_success "Data dir created: $DATA_DIR"

if [[ ! -d /opt/ssh-keys ]]; then
    mkdir -p /opt/ssh-keys
    log_info "Created /opt/ssh-keys"
fi

state_set CONTAINER_DIR "$CONTAINER_DIR"
state_set DATA_DIR "$DATA_DIR"

log_success "Directory setup complete"
