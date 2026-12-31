#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

for bin in yc docker jq zip; do
  command -v "$bin" >/dev/null || { echo "Требуется $bin" >&2; exit 1; }
done
docker info --format '{{.ServerVersion}}' >/dev/null

account=$(ensure_resource "$prefix-runtime" iam service-account)
for role in ydb.editor container-registry.images.puller functions.functionInvoker serverless-containers.containerInvoker; do
  cloud resource-manager folder add-access-binding "$FOLDER_ID" \
    --role "$role" --service-account-id "$account"
done

ensure_resource "$prefix-registry" container registry >/dev/null
db=$(ensure_resource "$prefix-db" ydb database --serverless)
for ((attempt = 0; attempt < 36; attempt++)); do
  status=$(cloud ydb database get "$db" --format json | jq -er '.status')
  [[ $status == RUNNING ]] && break
  sleep 5
done
[[ $status == RUNNING ]] || { echo "YDB не перешла в RUNNING: $status" >&2; exit 1; }

"$root/scripts/init-schema.sh"
"$root/scripts/update-function.sh"
"$root/scripts/update-containers.sh"

"$root/scripts/update-gateway.sh"
