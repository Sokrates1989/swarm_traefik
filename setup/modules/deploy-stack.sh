#!/bin/bash

# Guard: prevent loading this module multiple times
if [[ -n "${TRAEFIK_DEPLOY_STACK_LOADED:-}" ]]; then
  return
fi

# deploy_stack
# Deploys a Docker Swarm stack from the given compose file.
# Notes:
# - Renders the compose file through docker-compose/docker compose to resolve ${VAR} substitutions.
# Arguments:
# - $1: stack name
# - $2: compose file path
# - $3: env file path (optional)
deploy_stack() {
  local stack_name="$1"
  local stack_file="$2"
  local env_file="${3:-.env}"

  if [ -z "$stack_name" ] || [ -z "$stack_file" ]; then
    echo "❌ Missing stack name or stack file"
    return 1
  fi

  if [ ! -f "$stack_file" ]; then
    echo "❌ Stack file not found: $stack_file"
    return 1
  fi

  local compose_cmd
  if command -v docker-compose >/dev/null 2>&1; then
    compose_cmd=(docker-compose)
  elif docker compose version >/dev/null 2>&1; then
    compose_cmd=(docker compose)
  else
    echo "❌ Neither docker-compose nor 'docker compose' is available"
    return 1
  fi

  if [ -f "$env_file" ]; then
    echo "Loading deploy variables from $env_file"
    set -a
    # shellcheck disable=SC1090
    source "$env_file"
    set +a
  fi
  local compose_env_opt=()
  if [ -f "$env_file" ] && "${compose_cmd[@]}" --help 2>/dev/null | grep -q -- '--env-file'; then
    compose_env_opt=(--env-file "$env_file")
  fi

  echo ""
  echo "🚀 Deploying stack '$stack_name' using $stack_file"
  echo ""

  docker stack deploy -c <("${compose_cmd[@]}" -f "$stack_file" "${compose_env_opt[@]}" config) "$stack_name"
}

# remove_stack
# Removes a Docker Swarm stack.
# Arguments:
# - $1: stack name
remove_stack() {
  local stack_name="$1"
  if [ -z "$stack_name" ]; then
    echo "❌ Missing stack name"
    return 1
  fi

  echo ""
  read -p "Remove stack '$stack_name'? (y/N): " confirm
  if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    return 0
  fi

  docker stack rm "$stack_name"
}

TRAEFIK_DEPLOY_STACK_LOADED=1
