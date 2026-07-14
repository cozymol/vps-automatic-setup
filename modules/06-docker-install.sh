# Module: Docker Engine installation

log_info "Removing conflicting packages..."
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
    apt remove -y "$pkg" 2>/dev/null || true
done

log_info "Adding Docker GPG key and repository..."
ARCH=$(state_get ARCH "$(dpkg --print-architecture)")
OS_ID=$(state_get OS_ID "$(. /etc/os-release && echo "$ID")")
OS_CODENAME=$(state_get OS_CODENAME "$(. /etc/os-release && echo "$VERSION_CODENAME")")

install -m 0755 -d /etc/apt/keyrings
curl -fsSL "https://download.docker.com/linux/${OS_ID}/gpg" | gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${OS_ID} ${OS_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list

log_info "Installing Docker Engine..."
apt update
DEBIAN_FRONTEND=noninteractive apt install -y \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

SETUP_USER=$(state_get SETUP_USER)
if [[ -n "$SETUP_USER" ]] && id "$SETUP_USER" &>/dev/null; then
    usermod -aG docker "$SETUP_USER"
    log_info "Added $SETUP_USER to docker group"
else
    log_warn "No setup user in state - skipping docker group membership"
fi

log_info "Configuring Docker daemon..."
cat > /etc/docker/daemon.json <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "50m",
    "max-file": "3"
  }
}
EOF

# apt already started Docker during install (before daemon.json existed),
# so an explicit restart is required for the log rotation config to apply
systemctl enable docker
systemctl restart docker
log_success "Docker service enabled and restarted with log rotation config"

log_info "Verifying Docker installation..."
docker run --rm hello-world
log_success "Docker verification passed"

state_set DOCKER_INSTALLED true
log_success "Docker installation complete"
