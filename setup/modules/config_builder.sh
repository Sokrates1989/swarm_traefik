#!/bin/bash

# Guard: prevent loading this module multiple times
if [[ -n "${TRAEFIK_CONFIG_BUILDER_LOADED:-}" ]]; then
  return
fi

# ensure_env_file
# Ensures a .env exists. If missing, offers to create it from template.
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

  read -p "Create $env_file from $template_file? (Y/n): " create_env
  if [[ "$create_env" =~ ^[Nn]$ ]]; then
    echo "❌ Cannot continue without $env_file"
    return 1
  fi

  cp "$template_file" "$env_file"
  echo "✅ Created $env_file from template"
  return 0
}

# ensure_letsencrypt_files
# Ensures letsencrypt/acme.json exists (for HTTPS mode).
ensure_letsencrypt_files() {
  local dir="letsencrypt"
  local file="${dir}/acme.json"

  if [ -f "$file" ]; then
    echo "✅ $file exists"
    return 0
  fi

  echo "⚠️  $file not found"
  read -p "Create letsencrypt/acme.json now? (Y/n): " create_acme
  if [[ "$create_acme" =~ ^[Nn]$ ]]; then
    return 1
  fi

  mkdir -p "$dir"
  echo "{}" > "$file"
  chmod 600 "$file" 2>/dev/null || true
  echo "✅ Created $file"
  return 0
}

TRAEFIK_CONFIG_BUILDER_LOADED=1
