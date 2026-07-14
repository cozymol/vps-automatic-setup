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
        if [[ -f "$SSH_DIR/id_ed25519" ]]; then
            log_warn "SSH keypair already exists, skipping generation"
        else
            ssh-keygen -t ed25519 -f "$SSH_DIR/id_ed25519" -N "" -C "${SETUP_USER}@${SETUP_HOSTNAME}"
            log_success "SSH keypair generated"
        fi
        touch "$SSH_DIR/authorized_keys"
        grep -qxF "$(cat "$SSH_DIR/id_ed25519.pub")" "$SSH_DIR/authorized_keys" \
            || cat "$SSH_DIR/id_ed25519.pub" >> "$SSH_DIR/authorized_keys"
        ;;
    paste)
        while true; do
            PUB_KEY=$(ui_inputbox "SSH Public Key" "Paste the public key (ssh-ed25519 ... or ssh-rsa ...):" "")
            if [[ -z "$PUB_KEY" ]]; then
                log_warn "No key provided, skipping"
                break
            fi
            if [[ "$PUB_KEY" =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)[[:space:]] ]]; then
                touch "$SSH_DIR/authorized_keys"
                grep -qxF "$PUB_KEY" "$SSH_DIR/authorized_keys" \
                    || echo "$PUB_KEY" >> "$SSH_DIR/authorized_keys"
                log_success "Public key added to authorized_keys"
                break
            fi
            ui_msgbox "Invalid Key" "That does not look like a valid SSH public key.\nExpected format: ssh-ed25519 AAAA... comment"
        done
        ;;
esac

# Fix permissions
chmod 700 "$SSH_DIR"
chmod 600 "$SSH_DIR/authorized_keys" 2>/dev/null || true
[[ -f "$SSH_DIR/id_ed25519" ]] && chmod 600 "$SSH_DIR/id_ed25519"
[[ -f "$SSH_DIR/id_ed25519.pub" ]] && chmod 644 "$SSH_DIR/id_ed25519.pub"
chown -R "$SETUP_USER:$SETUP_USER" "$SSH_DIR"

# Copy keys to /opt/ssh-keys for easy retrieval - owned by the user so
# they can actually read them without sudo, directory closed to others
KEY_BACKUP="/opt/ssh-keys/$SETUP_USER"
install -d -m 755 /opt/ssh-keys
install -d -m 700 "$KEY_BACKUP"
if [[ -f "$SSH_DIR/id_ed25519" ]]; then
    cp "$SSH_DIR/id_ed25519" "$KEY_BACKUP/"
    cp "$SSH_DIR/id_ed25519.pub" "$KEY_BACKUP/"
    chmod 600 "$KEY_BACKUP/id_ed25519"
    chmod 644 "$KEY_BACKUP/id_ed25519.pub"
fi
cp "$SSH_DIR/authorized_keys" "$KEY_BACKUP/" 2>/dev/null || true
chown -R "$SETUP_USER:$SETUP_USER" "$KEY_BACKUP"

state_set SSH_KEY_PATH "$KEY_BACKUP"
state_set SETUP_USER "$SETUP_USER"
state_set SETUP_PUID "$(id -u "$SETUP_USER")"
state_set SETUP_PGID "$(id -g "$SETUP_USER")"

log_success "User setup complete: $SETUP_USER (UID=$(id -u "$SETUP_USER"), GID=$(id -g "$SETUP_USER"))"
