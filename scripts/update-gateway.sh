#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

account=$(resource_id "$prefix-runtime" iam service-account)
frontend=$(resource_id "$prefix-web" serverless function)
backend_a=$(resource_id "$prefix-api-a" serverless container)
backend_b=$(resource_id "$prefix-api-b" serverless container)
common="frontend=$frontend,serviceAccount=$account"
flags=(--spec "$root/infra/gateway.yaml" --variables "$common,backend=$backend_a"
  --canary-weight 50 --canary-variables "$common,backend=$backend_b")
gateway=$(resource_id "$prefix-gateway" serverless api-gateway)
if [[ -z $gateway ]]; then
  cloud serverless api-gateway create "$prefix-gateway" "${flags[@]}"
else
  cloud serverless api-gateway update "$gateway" "${flags[@]}"
fi

domain=$(cloud serverless api-gateway get "$prefix-gateway" --format json | jq -er '.domain')
printf '\nПриложение: https://%s/\nКаталог: https://console.yandex.cloud/folders/%s\n' "$domain" "$FOLDER_ID"
