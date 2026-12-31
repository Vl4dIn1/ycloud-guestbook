#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
prefix=${PREFIX:-guestbook}
front_version=${FRONTEND_VERSION:-1.0.0}
back_version=${BACKEND_VERSION:-1.0.0}

: "${FOLDER_ID:?Укажите ID отдельного каталога через FOLDER_ID}"
[[ $prefix =~ ^[a-z][a-z0-9-]{0,40}$ ]] || { echo "Некорректный PREFIX" >&2; exit 1; }
for version in "$front_version" "$back_version"; do
  [[ $version =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,80}$ ]] || { echo "Некорректная версия" >&2; exit 1; }
done

cloud() {
  yc --folder-id "$FOLDER_ID" "$@"
}

resource_id() {
  local name=$1
  shift
  cloud "$@" list --format json | jq -r --arg name "$name" '(. // [])[] | select(.name == $name) | .id'
}

ensure_resource() {
  local name=$1 service=$2 resource=$3 id
  shift 3
  id=$(resource_id "$name" "$service" "$resource")
  if [[ -z $id ]]; then
    id=$(cloud "$service" "$resource" create "$name" "$@" --format json | jq -er '.id')
  fi
  printf '%s\n' "$id"
}

database_url() {
  cloud ydb database get "$prefix-db" --format json | jq -er '.endpoint'
}
