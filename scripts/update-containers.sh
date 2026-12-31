#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

registry=$(resource_id "$prefix-registry" container registry)
account=$(resource_id "$prefix-runtime" iam service-account)
database=$(database_url)
: "${registry:?Сначала запустите deploy.sh}" "${account:?Сначала запустите deploy.sh}"

image=${BACKEND_IMAGE:-}
if [[ -z $image ]]; then
  image="cr.yandex/$registry/backend:$back_version-$(date -u +%Y%m%d%H%M%S)-$$"
  docker build --platform linux/amd64 --tag "$image" "$root/backend"
  temp=$(mktemp -d)
  trap 'rm -rf "$temp"' EXIT
  chmod 700 "$temp"
  # Храним авторизацию только внутри временного каталога этого запуска.
  auth=$(yc iam create-token | tr -d '\r\n' | { printf 'iam:'; cat; } | base64 | tr -d '\r\n')
  printf '{"auths":{"cr.yandex":{"auth":"%s"}}}\n' "$auth" > "$temp/config.json"
  docker_host=${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}
  env -u DOCKER_CONTEXT DOCKER_HOST="$docker_host" \
    docker --config "$temp" push --platform linux/amd64 "$image"
fi

for replica in a b; do
  id=$(ensure_resource "$prefix-api-$replica" serverless container)
  cloud serverless container revision deploy --container-id "$id" --image "$image" \
    --service-account-id "$account" --cores 1 --memory 256m --concurrency 4 \
    --execution-timeout 25s --environment \
    "YDB_CONNECTION_STRING=$database,USE_METADATA_CREDENTIALS=1,BACKEND_VERSION=$back_version,REPLICA=$replica"
done
