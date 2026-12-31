#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

image=$(docker build --quiet --platform linux/amd64 "$root/backend")
connection=$(database_url)
token=$(yc iam create-token)
YDB_CONNECTION_STRING="$connection" IAM_TOKEN="$token" \
  docker run --rm --interactive --platform linux/amd64 \
    --env YDB_CONNECTION_STRING --env IAM_TOKEN "$image" python -c '
import os
import sys

import ydb

with ydb.Driver(
    connection_string=os.environ["YDB_CONNECTION_STRING"],
    credentials=ydb.AccessTokenCredentials(os.environ["IAM_TOKEN"]),
) as driver:
    driver.wait(timeout=25)
    with ydb.QuerySessionPool(driver) as pool:
        pool.execute_with_retries(sys.stdin.read())
' < "$root/infra/schema.yql"
