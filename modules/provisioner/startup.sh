#!/bin/bash
set -e

echo "Starting Docker installation..."

sudo apt-get update
sudo apt-get install -y ca-certificates curl

sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/forward-drop.conf >/dev/null <<'EOF'
# Docker leaves FORWARD at ACCEPT when ip_forward is already on (99-p2w-wireguard.conf).
[Service]
ExecStartPost=-/usr/sbin/iptables -w -P FORWARD DROP
EOF
sudo systemctl daemon-reload

if ! command -v docker &> /dev/null; then
  echo "Docker not found, installing..."
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker $(whoami)
  echo "Docker installed successfully"
else
  echo "Docker already installed: $(docker --version)"
fi

if ! sudo docker --version &> /dev/null; then
  if [ ! -f /usr/bin/docker ]; then
    echo "Error: Docker installation failed - docker command not found"
    exit 1
  fi
fi

echo "Starting Docker service..."
sudo systemctl start docker
sudo systemctl enable docker

if ! sudo systemctl is-active --quiet docker; then
  echo "Error: Docker service failed to start"
  exit 1
fi

echo "Docker service is running"
sudo apt-get autoremove -y

echo "Docker installation completed successfully"
