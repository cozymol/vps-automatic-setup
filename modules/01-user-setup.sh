# Module: User and hostname setup

# Hostname
SETUP_HOSTNAME=$(ui_inputbox "Hostname" "Enter the system hostname:" "vps")
hostnamectl set-hostname "$SETUP_HOSTNAME"
sed -i "s/127.0.1.1.*/127.0.1.1\t$SETUP_HOSTNAME/" /etc/hosts
grep -q "127.0.1.1" /etc/hosts || echo "127.0.1.1	$SETUP_HOSTNAME" >> /etc/hosts
log_success "Hostname set to $SETUP_HOSTNAME"
state_set SETUP_HOSTNAME "$SETUP_HOSTNAME"

# Username
SETUP_USER=$(ui_inputbox "User Setup" "Enter the primary username:" "cozymol")

# Create group
if ! getent group allusers &>/dev/null; then
    groupadd allusers
    log_info "Created group 'allusers'"
fi

# Create user
if ! id "$SETUP_USER" &>/dev/null; then
    useradd -m -s /bin/bash -G sudo,users,allusers "$SETUP_USER"
    log_success "User '$SETUP_USER' created"
else
    usermod -aG sudo,users,allusers "$SETUP_USER"
    log_info "User '$SETUP_USER' already exists, ensured group membership"
fi

# SSH key handling
SSH_CHOICE=$(ui_menu "SSH Keys" "How do you want to set up SSH keys?" \
    "create" "Create new SSH keypair" \
    "paste" "Paste an existing public key")

USER_HOME="/home/$SETUP_USER"
SSH_DIR="$USER_HOME/.ssh"
mkdir -p "$SSH_DIR"

case "$SSH_CHOICE" in
    create)
        ssh-keygen -t ed25519 -f "$SSH_DIR/id_ed25519" -N "" -C "${SETUP_USER}@${SETUP_HOSTNAME}"
        cat "$SSH_DIR/id_ed25519.pub" >> "$SSH_DIR/authorized_keys"
        log_success "SSH keypair generated"
        ;;
    paste)
        PUB_KEY=$(ui_inputbox "SSH Public Key" "Paste the public key (ssh-ed25519 ... or ssh-rsa ...):" "")
        if [[ -n "$PUB_KEY" ]]; then
            echo "$PUB_KEY" >> "$SSH_DIR/authorized_keys"
            log_success "Public key added to authorized_keys"
        else
            log_warn "No key provided, skipping"
        fi
        ;;
esac

# Fix permissions
chmod 700 "$SSH_DIR"
chmod 600 "$SSH_DIR/authorized_keys" 2>/dev/null || true
[[ -f "$SSH_DIR/id_ed25519" ]] && chmod 600 "$SSH_DIR/id_ed25519"
[[ -f "$SSH_DIR/id_ed25519.pub" ]] && chmod 644 "$SSH_DIR/id_ed25519.pub"
chown -R "$SETUP_USER:$SETUP_USER" "$SSH_DIR"

# Copy keys to /opt/ssh-keys for easy retrieval
KEY_BACKUP="/opt/ssh-keys/$SETUP_USER"
mkdir -p "$KEY_BACKUP"
if [[ -f "$SSH_DIR/id_ed25519" ]]; then
    cp "$SSH_DIR/id_ed25519" "$KEY_BACKUP/"
    cp "$SSH_DIR/id_ed25519.pub" "$KEY_BACKUP/"
    chmod 600 "$KEY_BACKUP/id_ed25519"
    chmod 644 "$KEY_BACKUP/id_ed25519.pub"
fi
cp "$SSH_DIR/authorized_keys" "$KEY_BACKUP/" 2>/dev/null || true

state_set SETUP_USER "$SETUP_USER"
state_set SETUP_PUID "$(id -u "$SETUP_USER")"
state_set SETUP_PGID "$(id -g "$SETUP_USER")"

log_success "User setup complete: $SETUP_USER (UID=$(id -u "$SETUP_USER"), GID=$(id -g "$SETUP_USER"))"
