#!/bin/bash
#
# Read a small allowlist of plain dotenv assignments as data. Never execute
# shell expressions or let a different checkout's exported values win.

# Print the last simple value of a key in an existing file, removing outer quotes.
read_env_value() {
  local value
  value="$(sed -n "s/^$1=//p" "${2:-.env}" | tail -n 1)"
  value=${value%$'\r'}
  case $value in
    \"*\"|\'*\') value=${value:1:-1} ;;
  esac
  printf '%s' "$value"
}

# Patch one setting in a private file, keeping unrelated entries and comments.
set_env() {
  local key=$1 value=$2 file=${3:-.env}
  [[ $value != *$'\n'* && $value != *$'\r'* ]] || fail invalid
  awk -v prefix="$key=" 'index($0, prefix) != 1' "$file" >"${work:?}/edited"
  printf '%s=%s\n' "$key" "$value" >>"$work/edited"
  mv -f -- "$work/edited" "$file"
}

# Back up operator files before replacing inputs or adopting newer templates.
backup_config() {
  local file
  [[ ! -L .traefik-backups ]] || fail invalid
  mkdir -p .traefik-backups
  backup="$(mktemp -d .traefik-backups/config.XXXXXXXX)"
  for file in .env config-stack.yml; do
    if [[ -f $file ]]; then cp -p -- "$file" "$backup/"; fi
  done
  msg backup "$PWD/$backup"
}

# Only allow reviewed release numbers from the supported major version.
valid_version() {
  [[ $1 =~ ^v?3\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

# Validate a public hostname before embedding it in a Traefik rule or curl URL.
valid_host() {
  local label
  local -a labels
  [[ $1 == *.* && $1 != *. && $1 != *..* && ${#1} -lt 254 ]] || return 1
  IFS=. read -r -a labels <<<"$1"
  for label in "${labels[@]}"; do
    [[ $label =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]] || return 1
  done
}

# Populate only the stack's known inputs. Reject unconverted legacy stacks.
load_config() {
  local key value input=${1:-.env} stack=${2:-config-stack.yml}
  [[ -f $input && -f $stack && ! -L $input && ! -L $stack ]] || fail missing
  for key in TRAEFIK_MODE TRAEFIK_IMAGE_NAME TRAEFIK_IMAGE_VERSION ROOT_PATH_CONFIG ACME_EMAIL \
    TRUSTED_PROXY_CIDR CATAPP_ENABLED DOMAIN CATAPP_URL TRAEFIK_DASHBOARD_ENABLED \
    TRAEFIK_DASHBOARD_URL DASHBOARD_SECRET SMOKE_URL; do
    value="$(read_env_value "$key" "$input")"
    export "$key=$value"
  done
  [[ -n $TRAEFIK_MODE ]] || fail legacy
  grep -q 'TRAEFIK_IMAGE_VERSION' "$stack" || fail legacy
  valid_version "$TRAEFIK_IMAGE_VERSION" || fail invalid
  [[ $TRAEFIK_IMAGE_NAME =~ ^[a-z0-9][a-z0-9./:_-]*$ ]] || fail invalid
  case $TRAEFIK_MODE in
    https)
      [[ $ROOT_PATH_CONFIG == /* && $ROOT_PATH_CONFIG != / && $ACME_EMAIL =~ ^[^[:space:]@]+@[^[:space:]@]+\.([^[:space:]@]+)$ ]] || fail invalid
      grep -q -- '--entrypoints.https.address=' "$stack" || fail invalid ;;
    http)
      [[ $TRUSTED_PROXY_CIDR =~ ^[0-9A-Fa-f:.]+/[0-9]{1,3}$ && $TRUSTED_PROXY_CIDR != */0 ]] || fail invalid
      grep -qi -- 'http.forwardedheaders.trustedips=' "$stack" || fail invalid ;;
    *) fail invalid ;;
  esac
  [[ -z $SMOKE_URL || ( $SMOKE_URL == https://* && $SMOKE_URL != *@* ) ]] || fail invalid
  stack_files=(-c "$stack")
  case $CATAPP_ENABLED in
    true)
      valid_host "$DOMAIN" && valid_host "$CATAPP_URL" && [[ $DOMAIN != "$CATAPP_URL" ]] || fail invalid
      stack_files+=(-c setup/stacks/catapp.yml)
      if [[ $TRAEFIK_MODE == https ]]; then stack_files+=(-c setup/stacks/catapp-https.yml); fi ;;
    false|'') ;;
    *) fail invalid ;;
  esac
  case $TRAEFIK_DASHBOARD_ENABLED in
    true)
      valid_host "$TRAEFIK_DASHBOARD_URL" && [[ $DASHBOARD_SECRET =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]] || fail invalid
      [[ $TRAEFIK_DASHBOARD_URL != "$DOMAIN" && $TRAEFIK_DASHBOARD_URL != "$CATAPP_URL" ]] || fail invalid
      stack_files+=(-c setup/stacks/dashboard.yml -c "setup/stacks/dashboard-$TRAEFIK_MODE.yml") ;;
    false|'') ;;
    *) fail invalid ;;
  esac
}

# Prepare local ACME storage without truncating existing certificates.
ensure_letsencrypt_files() {
  local dir="$ROOT_PATH_CONFIG/letsencrypt"
  [[ $TRAEFIK_MODE == https && ! -L $dir && ! -L $dir/acme.json ]] || fail invalid
  mkdir -p -- "$dir"
  chmod 700 -- "$dir"
  if [[ ! -e $dir/acme.json ]]; then (set -C; : >"$dir/acme.json"); fi
  [[ -f $dir/acme.json ]] || fail invalid
  chmod 600 -- "$dir/acme.json"
}
