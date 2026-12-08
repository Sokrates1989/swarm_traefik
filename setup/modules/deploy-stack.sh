#!/bin/bash
#
# Render with the same Swarm loader and file list used by stack deploy.
# No shell sourcing, Compose-only fields, broad pruning or second interpolation.

# Render offline for review and verify the actual controller image and ping check.
render_stack() {
  # The ordered file list comes from load_config in config_builder.sh.
  # shellcheck disable=SC2154
  docker stack config "${stack_files[@]}" >"${work:?}/stack.yml"
  grep -Fxq "    image: $TRAEFIK_IMAGE_NAME:$TRAEFIK_IMAGE_VERSION" "$work/stack.yml" || fail invalid
  grep -q -- '--ping=true' "$work/stack.yml" || fail invalid
  if grep -qi -- '--api.insecure=true' "$work/stack.yml"; then fail invalid; fi
  cat "$work/stack.yml"
}

# Deploy the selected configuration and wait for every requested service.
deploy_stack() {
  local service
  render_stack >/dev/null
  if [[ $CATAPP_ENABLED == true ]]; then find_demos; fi
  if [[ $TRAEFIK_DASHBOARD_ENABLED == true ]]; then
    docker secret inspect "$DASHBOARD_SECRET" >/dev/null
  fi
  if [[ $TRAEFIK_MODE == https ]]; then ensure_letsencrypt_files; fi
  ensure_network
  docker stack deploy --resolve-image changed "${stack_files[@]}" traefik
  wait_service traefik_traefik "$TRAEFIK_IMAGE_NAME:$TRAEFIK_IMAGE_VERSION" || {
    diagnose traefik_traefik
    return 1
  }
  if [[ $CATAPP_ENABLED == true ]]; then
    for service in traefik_catapp traefik_catapp_subdomain; do
      wait_service "$service" || { diagnose "$service"; return 1; }
    done
  fi
  docker stack services traefik
}

# Check the public HTTPS response with normal certificate verification. Require
# route-specific headers for Catapp and the authentication challenge for admin.
probe() {
  local url=$1 kind=$2 code attempts=${3:-20}
  local headers="$work/headers"
  while (( attempts-- > 0 )); do
    if code="$(curl -sS --max-time 6 -D "$headers" -o /dev/null -w '%{http_code}' -- "$url")"; then
      case $kind in
        host|path)
          if [[ $code == 2?? ]] && grep -Eiq "^X-Traefik-Setup: ${kind}[[:space:]]*$" "$headers"; then return 0; fi ;;
        dashboard)
          if [[ $code == 401 ]] && grep -Eiq '^WWW-Authenticate: Basic' "$headers"; then return 0; fi ;;
        removed)
          if [[ $code != 000 && $code != 5?? ]] && ! grep -qi '^X-Traefik-Setup:' "$headers"; then return 0; fi ;;
        smoke) if [[ $code == 2?? ]]; then return 0; fi ;;
      esac
    fi
    if (( attempts > 0 )); then sleep 3; fi
  done
  msg probe_failed "$kind" >&2
  return 1
}

# Verify enabled public routes independently of Swarm replica counts.
verify_routes() {
  if [[ $CATAPP_ENABLED == true ]]; then
    msg test_urls "$DOMAIN" "$CATAPP_URL"
    probe "https://$DOMAIN/catapp/" path || return 1
    probe "https://$CATAPP_URL/" host || return 1
  fi
  if [[ $TRAEFIK_DASHBOARD_ENABLED == true ]]; then
    msg dashboard_url "$TRAEFIK_DASHBOARD_URL"
    probe "https://$TRAEFIK_DASHBOARD_URL/dashboard/" dashboard || return 1
    probe "https://$TRAEFIK_DASHBOARD_URL/api/overview" dashboard || return 1
  fi
  if [[ -n $SMOKE_URL ]]; then probe "$SMOKE_URL" smoke 4 || return 1; fi
  msg verified
}
