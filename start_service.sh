#!/bin/bash

set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f .env ]; then
  echo "Missing .env: copy .env.example to .env and edit it first" >&2
  exit 1
fi
source .env

mkdir -p "$MEDIA_PATH"/arr/data/{torrents,media}/{tv,movies,music,books}
mkdir -p "$MEDIA_PATH"/arr/data/downloads/auto_extract

# write/update a variable in .env
set_env() {
  local key="$1" value="$2"
  if grep -q "^${key}=" .env; then
    sed -i "s|^${key}=.*|${key}=${value}|" .env
  else
    # start on a new line even if the file does not end with one
    [ -z "$(tail -c 1 .env)" ] || echo >> .env
    echo "${key}=${value}" >> .env
  fi
}

key_from_config() {
  local file="$1"
  [ -f "$file" ] || return 0
  sed -n 's:.*<ApiKey>\([^<]*\)</ApiKey>.*:\1:p' "$file" | head -n 1
}

ensure_key() {
  local name="$1"
  local config_xml="$2"      # host path of config.xml
  local var="${name}_API_KEY"

  local existing
  existing="$(key_from_config "$config_xml")"
  if [ -n "$existing" ]; then
    set_env "$var" "$existing"
  else
    set_env "$var" "$(openssl rand -hex 16)"
  fi
}

ensure_key SONARR ./sonarr/config/config.xml
ensure_key RADARR ./radarr/config/config.xml

echo "Starting services ..."
docker compose up -d --build
