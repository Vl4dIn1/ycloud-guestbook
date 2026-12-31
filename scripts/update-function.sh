#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

function_id=$(ensure_resource "$prefix-web" serverless function)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
(cd "$root/frontend" && zip -q "$temp/frontend.zip" main.py index.html)
cloud serverless function version create --function-id "$function_id" \
  --runtime python312 --entrypoint main.handler --memory 128m --execution-timeout 5s \
  --source-path "$temp/frontend.zip" --environment "FRONTEND_VERSION=$front_version"
