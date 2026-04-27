#!/bin/sh
set -eu

IMAGE_TAG="${IMAGE_TAG:-yapi-pub:test}"
WORK_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$WORK_DIR"
}

trap cleanup EXIT

docker build -t "$IMAGE_TAG" .

MISSING_ENV_OUTPUT="$(docker run --rm "$IMAGE_TAG" validate 2>&1 || true)"

case "$MISSING_ENV_OUTPUT" in
  *"YAPI_ADMIN_EMAIL"*)
    ;;
  *)
    printf 'Expected missing environment validation error, got:\n%s\n' "$MISSING_ENV_OUTPUT" >&2
    exit 1
    ;;
esac

mkdir -p "$WORK_DIR/data"

docker run --rm \
  -v "$WORK_DIR/data:/data/yapi" \
  -e YAPI_ADMIN_EMAIL=admin@example.com \
  -e YAPI_ADMIN_PASSWORD=supersecret123 \
  -e YAPI_DB_HOST=mongodb \
  -e YAPI_DB_NAME=yapi \
  "$IMAGE_TAG" validate

docker run --rm \
  -v "$WORK_DIR/data:/data/yapi" \
  --entrypoint node \
  "$IMAGE_TAG" \
  -e "const fs=require('fs'); const config=JSON.parse(fs.readFileSync('/data/yapi/config.json','utf8')); if(config.adminAccount!=='admin@example.com') throw new Error('adminAccount mismatch'); if(config.db.servername!=='mongodb') throw new Error('db host mismatch'); if(config.db.DATABASE!=='yapi') throw new Error('db name mismatch'); if(config.port!=='3000') throw new Error('port mismatch'); console.log('Config validation passed');"
