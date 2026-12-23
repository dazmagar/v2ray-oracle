#!/bin/bash
# Runs on the VM: consistent copy of ~/x-ui while the panel keeps running.
# Last line of output: "<staging dir> <sha256 of x-ui.db>", or NO_XUI when there is nothing to back up.
set -euo pipefail
umask 077

SRC="$HOME/x-ui"
if [ ! -f "$SRC/db/x-ui.db" ]; then
  echo "NO_XUI"
  exit 0
fi

OUT=$(mktemp -d "$HOME/x-ui-snapshot.XXXXXX")
trap 'sudo rm -rf "$OUT"' ERR
mkdir "$OUT/db"
sudo python3 - "$SRC/db/x-ui.db" "$OUT/db/x-ui.db" <<'PY'
import sqlite3, sys
src = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
dst = sqlite3.connect(sys.argv[2])
src.backup(dst)
if dst.execute("pragma integrity_check").fetchone() != ("ok",):
    sys.exit("integrity_check failed")
if not dst.execute("select count(*) from sqlite_master where name = 'inbounds'").fetchone()[0]:
    sys.exit("no inbounds table: not a 3x-ui database")
PY
sudo cp -r "$SRC/cert" "$OUT/"
if [ -f "$SRC/db/system_metrics.gob" ]; then
  sudo cp "$SRC/db/system_metrics.gob" "$OUT/db/"
fi
sudo chown -R "$(id -u):$(id -g)" "$OUT"
echo "$OUT $(sha256sum "$OUT/db/x-ui.db" | cut -d' ' -f1)"
