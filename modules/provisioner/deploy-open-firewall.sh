#!/bin/sh
# Open host INPUT, OCI NSG handles filtering; keep Docker and WireGuard FORWARD rules (OpenSSH local-exec; Unix).

set -e

PRIVATE_KEY_PATH="${PRIVATE_KEY_PATH:-}"
USER="${USER:-}"
INSTANCE_IP="${INSTANCE_IP:-}"

if [ -z "$PRIVATE_KEY_PATH" ] || [ -z "$USER" ] || [ -z "$INSTANCE_IP" ]; then
  echo "Error: Required environment variables not set (PRIVATE_KEY_PATH, USER, INSTANCE_IP)"
  exit 1
fi

if ! command -v ssh >/dev/null 2>&1; then
  echo "Error: ssh not found"
  exit 1
fi

SSH_OPTS="-i $PRIVATE_KEY_PATH -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
TARGET="$USER@$INSTANCE_IP"

ssh $SSH_OPTS "$TARGET" "
set -e
if command -v ufw >/dev/null 2>&1 || [ -x /usr/sbin/ufw ]; then
  sudo /usr/sbin/ufw disable 2>/dev/null || true
  echo 'ufw disabled'
fi
sudo iptables -P INPUT ACCEPT 2>/dev/null || true
sudo iptables -F INPUT 2>/dev/null || true
sudo iptables -D FORWARD -j REJECT --reject-with icmp-host-prohibited 2>/dev/null || true
# The Oracle image restores its REJECT rules from /etc/iptables on every boot.
sudo systemctl disable netfilter-persistent 2>/dev/null || true
# ufw disable resets FORWARD to ACCEPT; Docker sets DROP only when it starts.
if systemctl is-active --quiet docker; then
  sudo iptables -w -P FORWARD DROP
fi
echo 'Host INPUT open (OCI NSG filters); FORWARD left to Docker'
"
