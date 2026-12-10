#!/bin/sh
set -eu

# Render/Fly memasang volume sebagai root. Chown sekali di awal, lalu turun ke pengguna node
# agar proses aplikasi tetap berjalan tanpa hak root.
if [ "$(id -u)" = "0" ]; then
  mkdir -p "${UPLOAD_DIR:-/data/uploads}" "$(dirname "${DB_FILE:-/data/washtrack.db}")"
  chown -R node:node /data
  exec gosu node "$@"
fi

exec "$@"
