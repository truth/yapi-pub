#!/bin/sh
set -eu

info() {
  printf 'INFO: %s\n' "$*"
}

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

YAPI_HOME="${YAPI_HOME:-/opt/yapi}"
YAPI_DATA_DIR="${YAPI_DATA_DIR:-/data/yapi}"
MODE="${1:-start}"

link_path() {
  target="$1"
  link="$2"
  rm -rf "$link"
  ln -s "$target" "$link"
}

prepare_runtime_layout() {
  mkdir -p "$YAPI_DATA_DIR/log"
  link_path "$YAPI_DATA_DIR/config.json" "$YAPI_HOME/config.json"
  link_path "$YAPI_DATA_DIR/init.lock" "$YAPI_HOME/init.lock"
  link_path "$YAPI_DATA_DIR/log" "$YAPI_HOME/log"
}

render_runtime_config() {
  node /usr/local/bin/render-config.js
}

detect_admin_state() {
  set +e
  node /usr/local/bin/admin-management.js status
  status_code=$?
  set -e
  return "$status_code"
}

sync_admin_password() {
  node /usr/local/bin/admin-management.js sync-password
}

initialize_if_needed() {
  if [ -f "$YAPI_DATA_DIR/init.lock" ]; then
    info "Existing init.lock found in $YAPI_DATA_DIR; skipping installation."
    sync_admin_password
    return 0
  fi

  set +e
  detect_admin_state
  admin_state=$?
  set -e

  case "$admin_state" in
    0)
      info "No YApi admin found in MongoDB; running first-time initialization."
      (cd "$YAPI_HOME" && node server/install.js)
      ;;
    10)
      info "Detected an existing YApi admin that matches YAPI_ADMIN_EMAIL; recreating init.lock."
      touch "$YAPI_DATA_DIR/init.lock"
      ;;
    11)
      fail "MongoDB already contains a YApi admin with a different email. Set YAPI_ADMIN_EMAIL to the existing admin or start with a fresh database."
      ;;
    *)
      fail "Unable to inspect MongoDB initialization state (exit $admin_state)."
      ;;
  esac

  sync_admin_password
}

start_app() {
  exec node "$YAPI_HOME/server/app.js"
}

prepare_runtime_layout
render_runtime_config

case "$MODE" in
  start|app)
    if [ "${YAPI_AUTO_INIT:-true}" = "true" ]; then
      initialize_if_needed
    elif [ ! -f "$YAPI_DATA_DIR/init.lock" ]; then
      fail "YApi is not initialized. Run the container with the 'init' command once or enable YAPI_AUTO_INIT=true."
    fi
    start_app
    ;;
  init)
    initialize_if_needed
    ;;
  validate)
    info "Runtime configuration validated successfully."
    ;;
  *)
    fail "Unsupported command '$MODE'. Use one of: start, init, validate."
    ;;
esac
