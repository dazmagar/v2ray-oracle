#!/bin/sh
set -e

PRIVATE_KEY_PATH="${PRIVATE_KEY_PATH:-${TF_VAR_privatekeypath}}"
USER="${USER:-${TF_VAR_user}}"
INSTANCE_IP="${INSTANCE_IP:-${TF_VAR_instance_ip}}"
BACKUP_PATH="${BACKUP_PATH:-${TF_VAR_backup_path}}"

if [ -z "$PRIVATE_KEY_PATH" ] || [ -z "$USER" ] || [ -z "$INSTANCE_IP" ] || [ -z "$BACKUP_PATH" ]; then
  echo "Error: Required environment variables not set"
  exit 1
fi

if ! command -v ssh >/dev/null 2>&1; then
  echo "Error: ssh command not found"
  exit 1
fi

if ! command -v scp >/dev/null 2>&1; then
  echo "Error: scp command not found"
  exit 1
fi

SSH_OPTS="-i $PRIVATE_KEY_PATH -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
TARGET="$USER@$INSTANCE_IP"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
DATED="$BACKUP_PATH/$(date +%Y)/xui.backup.$TIMESTAMP"
INCOMING="$BACKUP_PATH/incoming.$TIMESTAMP"
REMOTE_SCRIPT="/tmp/xui-snapshot.$TIMESTAMP.$$.sh"

mkdir -p "$(dirname "$DATED")"
echo "Starting 3x-ui backup at $TIMESTAMP into $BACKUP_PATH"

scp $SSH_OPTS "$SCRIPT_DIR/snapshot.sh" "$TARGET:$REMOTE_SCRIPT"
RESULT=$(ssh $SSH_OPTS "$TARGET" "bash $REMOTE_SCRIPT" | tail -n 1)
if [ "$RESULT" = "NO_XUI" ]; then
  echo "No 3x-ui data on the instance; nothing to back up"
  exit 0
fi
REMOTE_DIR=${RESULT% *}
EXPECTED=${RESULT##* }
if [ -z "$RESULT" ] || [ "$REMOTE_DIR" = "$RESULT" ]; then
  echo "Error: snapshot failed on the instance; previous backup left as is"
  exit 1
fi

scp $SSH_OPTS -r "$TARGET:$REMOTE_DIR" "$INCOMING" || true
ssh $SSH_OPTS "$TARGET" "rm -rf '$REMOTE_DIR' $REMOTE_SCRIPT" || true
if ! echo "$EXPECTED  $INCOMING/db/x-ui.db" | sha256sum -c - >/dev/null 2>&1; then
  rm -rf "$INCOMING"
  echo "Error: downloaded backup does not match the server; previous backup left as is"
  exit 1
fi

cp -r "$INCOMING" "$DATED"
rm -rf "$BACKUP_PATH/current"
mv "$INCOMING" "$BACKUP_PATH/current"
echo "Backup verified: $DATED"
