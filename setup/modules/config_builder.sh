#!/bin/bash

# Guard: prevent loading this module multiple times.
if [[ -n "${TRAEFIK_CONFIG_BUILDER_LOADED:-}" ]]; then
  return
fi

# ensure_env_file
# Ensures a private .env exists. If missing, offers to create it from template.
#
# Arguments:
# - $1: env file path (default: .env)
# - $2: template file path (default: .env.template)
ensure_env_file() {
  local env_file="${1:-.env}"
  local template_file="${2:-.env.template}"

  if [ -f "$env_file" ]; then
    echo "✅ $env_file exists"
    return 0
  fi

  echo "⚠️  $env_file not found"
  if [ ! -f "$template_file" ]; then
    echo "❌ Template file not found: $template_file"
    return 1
  fi

  read -r -p "Create $env_file from $template_file? (Y/n): " create_env
  if [[ "$create_env" =~ ^[Nn]$ ]]; then
    echo "❌ Cannot continue without $env_file"
    return 1
  fi

  cp "$template_file" "$env_file"
  chmod 600 "$env_file"
  echo "✅ Created $env_file from template"
  return 0
}

# read_env_value
# Reads one simple KEY=VALUE entry without executing the dotenv file.
#
# Arguments:
# - $1: dotenv key.
# - $2: env file path (default: .env).
read_env_value() {
  local key="$1"
  local env_file="${2:-.env}"
  local value

  value="$(sed -n "s/^${key}=//p" "$env_file" | tail -n 1)"
  value="${value%\"}"
  value="${value#\"}"
  value="${value%\'}"
  value="${value#\'}"
  printf '%s\n' "$value"
}

# ensure_letsencrypt_files
# Ensures the configured Let's Encrypt state directory and acme.json exist.
#
# Arguments:
# - $1: env file path (default: .env).
ensure_letsencrypt_files() {
  local env_file="${1:-.env}"
  local root_path
  local dir
  local file

  if [ ! -f "$env_file" ]; then
    echo "❌ Environment file not found: $env_file"
    return 1
  fi

  root_path="$(read_env_value ROOT_PATH_CONFIG "$env_file")"
  if [[ -z "$root_path" || "$root_path" != /* || "$root_path" == "/" ]]; then
    echo "❌ ROOT_PATH_CONFIG must be an absolute non-root path in $env_file"
    return 1
  fi

  dir="${root_path}/letsencrypt"
  file="${dir}/acme.json"

  if [ -f "$file" ]; then
    chmod 600 "$file"
    echo "✅ $file exists"
    return 0
  fi

  echo "⚠️  $file not found"
  read -r -p "Create $file now? (Y/n): " create_acme
  if [[ "$create_acme" =~ ^[Nn]$ ]]; then
    return 1
  fi

  install -d -m 700 "$dir"
  printf '{}\n' >"$file"
  chmod 600 "$file"
  echo "✅ Created $file"
  return 0
}

TRAEFIK_CONFIG_BUILDER_LOADED=1
