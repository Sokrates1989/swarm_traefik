#!/bin/bash
#
# Guide a new deployment through two public probes. Existing installations
# can adopt the baseline explicitly without exposing demonstration routes.

# Prompt with a default, writing only the selected value to stdout.
prompt_default() {
  local answer
  answer="$(ask "$1" "$2")" || return 1
  printf '%s' "${answer:-$2}"
}

# Build private candidates first. Adoption deliberately replaces the stack
# only after confirmation and preserves unrelated environment entries.
prepare_config() {
  local action=$1 mode=https template=config-stack.yml.template domain host value
  local env="${work:?}/candidate"
  if [[ -f .env ]]; then
    cp -- .env "$env"
    if [[ -f config-stack.yml ]] && ! grep -q -- '--entrypoints.https.address=' config-stack.yml; then mode=http; fi
  else
    cp -- env.template "$env"
  fi
  mode="$(prompt_default mode "$mode")"
  case $mode in
    https)
      value="$(read_env_value ROOT_PATH_CONFIG "$env")"
      value="$(prompt_default root "${value:-$PWD/config}")"
      [[ $value == /* && $value != / ]] || fail invalid
      set_env ROOT_PATH_CONFIG "$value" "$env"
      value="$(read_env_value ACME_EMAIL "$env")"
      if [[ $value == CHANGE_ME || -z $value ]] && [[ -f config-stack.yml ]]; then
        value="$(sed -n 's/.*--certificatesresolvers\.le\.acme\.email=\([^$" ]*@[^" ]*\).*/\1/p' config-stack.yml | head -n 1)"
      fi
      value="$(prompt_default email "$value")"
      [[ $value =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] || fail invalid
      set_env ACME_EMAIL "$value" "$env" ;;
    http)
      template=config-stack-no-https.yaml.template
      value="$(read_env_value TRUSTED_PROXY_CIDR "$env")"
      if [[ -z $value && -f config-stack.yml ]]; then
        value="$(sed -n 's/.*--entrypoints\.http\.forwardedheaders\.trustedips=\([0-9A-Fa-f:./]*\).*/\1/ip' config-stack.yml | head -n 1)"
      fi
      value="$(prompt_default proxy "$value")"
      [[ -n $value ]] || fail invalid
      set_env TRUSTED_PROXY_CIDR "$value" "$env" ;;
    *) fail invalid ;;
  esac
  set_env TRAEFIK_MODE "$mode" "$env"
  value="$(read_env_value TRAEFIK_IMAGE_NAME "$env")"
  set_env TRAEFIK_IMAGE_NAME "${value:-traefik}" "$env"
  value="$(read_env_value TRAEFIK_IMAGE_VERSION "$env")"
  if [[ $action == adopt && -z $value ]]; then value=latest; fi
  value="$(prompt_default version "${value:-$(read_env_value TRAEFIK_IMAGE_VERSION env.template)}")"
  if [[ $value == latest ]]; then value="$(latest_version)" || fail release_failed; fi
  valid_version "$value" || fail invalid
  set_env TRAEFIK_IMAGE_VERSION "$value" "$env"
  set_env TRAEFIK_DASHBOARD_ENABLED false "$env"
  if [[ $action == setup ]]; then
    msg dns
    domain="$(ask domain)"
    host="$(prompt_default cat_host "catapp.$domain")"
    valid_host "$domain" && valid_host "$host" && [[ $host != "$domain" ]] || fail invalid
    set_env DOMAIN "$domain" "$env"
    set_env CATAPP_URL "$host" "$env"
    set_env CATAPP_ENABLED true "$env"
  else
    set_env CATAPP_ENABLED false "$env"
  fi
  load_config "$env" "$template"
  render_stack >/dev/null
  msg candidate "$template" "$value"
  confirm install || fail cancelled
  backup_config
  cp -- "$template" "$work/stack"
  chmod 600 "$work/stack" "$env"
  mv -f -- "$work/stack" config-stack.yml
  mv -f -- "$env" .env
}

# Create a bcrypt users file via htpasswd's protected terminal prompt.
# Only the secret's name enters the repository-local environment.
configure_dashboard() {
  local host secret users
  msg dashboard_dns
  host="$(ask dashboard_host)"
  valid_host "$host" || fail invalid
  [[ $host != "${DOMAIN:-}" && $host != "$CATAPP_URL" ]] || fail invalid
  command -v htpasswd >/dev/null || fail need_htpasswd
  msg credentials
  users="$(htpasswd -nB -C 10 admin)"
  [[ $users == admin:* ]] || fail invalid
  secret="traefik-dashboard-$(date +%s)-$RANDOM"
  printf '%s\n' "$users" | docker secret create "$secret" - >/dev/null
  unset users
  backup_config
  cp -- .env "$work/dashboard"
  set_env TRAEFIK_DASHBOARD_URL "$host" "$work/dashboard"
  set_env DASHBOARD_SECRET "$secret" "$work/dashboard"
  set_env TRAEFIK_DASHBOARD_ENABLED true "$work/dashboard"
  mv -f -- "$work/dashboard" .env
  load_config
}

# Reject unrelated services before deployment can overwrite their labels.
# Collect only verified demo services, including a partially completed cleanup.
find_demos() {
  local name labels services
  services="$(docker service ls --format '{{.Name}}')"
  owned=()
  for name in traefik_catapp traefik_catapp_subdomain; do
    if ! grep -Fxq "$name" <<<"$services"; then continue; fi
    labels="$(docker service inspect "$name" --format '{{index .Spec.Labels "com.docker.stack.namespace"}} {{index .Spec.Labels "io.swarm-traefik.setup"}}')"
    [[ $labels == 'traefik catapp' ]] || fail ownership
    owned+=("$name")
  done
}

# Keep the environment resumable until the known services have disappeared.
remove_demos() {
  local remaining i
  find_demos
  if (( ${#owned[@]} )); then docker service rm "${owned[@]}"; fi
  for ((i=0; i<30; i++)); do
    remaining="$(docker stack services traefik --format '{{.Name}}')"
    if ! grep -Eq '^traefik_catapp(_subdomain)?$' <<<"$remaining"; then return 0; fi
    sleep 2
  done
  fail ownership
}

# The explicit cleanup action also allows recovery when public DNS was wrong.
finish_setup() {
  local domain=$DOMAIN host=$CATAPP_URL
  [[ $CATAPP_ENABLED == true ]] || fail no_demos
  confirm cleanup || fail paused
  backup_config
  sed -E '/^(CATAPP_ENABLED|DOMAIN|CATAPP_URL)=/d' .env >"$work/production"
  remove_demos
  mv -f -- "$work/production" .env
  load_config
  deploy_stack
  probe "https://$domain/catapp/" removed
  probe "https://$host/" removed
  verify_routes
  msg finished
}

# Run a fresh setup or resume the private configuration left by an interrupted
# check. Existing production files require the separate adoption decision.
setup_wizard() {
  local action=$1
  [[ ! -L .env && ! -L config-stack.yml ]] || fail invalid
  if [[ $action == adopt ]]; then
    [[ -f .env && -f config-stack.yml ]] || fail missing
    confirm adopt || fail cancelled
    prepare_config adopt
  elif [[ ! -e config-stack.yml ]]; then
    prepare_config setup
  elif [[ ! -e .env ]]; then
    fail missing
  fi
  load_config
  if [[ $action == setup && $CATAPP_ENABLED != true ]]; then fail no_demos; fi
  confirm_target
  deploy_stack
  verify_routes
  if [[ $action == setup ]]; then confirm browser || fail paused; fi
  if [[ $TRAEFIK_DASHBOARD_ENABLED != true ]] && confirm dashboard; then
    configure_dashboard
    deploy_stack
    verify_routes
  fi
  if [[ $TRAEFIK_DASHBOARD_ENABLED == true ]]; then confirm login || fail paused; fi
  if [[ $action == setup ]]; then finish_setup; fi
}
