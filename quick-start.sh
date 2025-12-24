#!/bin/bash
#
# quick-start.sh
#
# Quick start tool for swarm-traefik.
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP_DIR="${SCRIPT_DIR}/setup"
MODULE_DIR="${SETUP_DIR}/modules"

# Source modules
source "${MODULE_DIR}/docker_helpers.sh"
source "${MODULE_DIR}/config_builder.sh"
source "${MODULE_DIR}/deploy-stack.sh"
source "${MODULE_DIR}/menu_handlers.sh"

echo "🔍 Swarm Traefik - Quick Start"
echo "=============================="
echo ""

if ! check_docker_swarm; then
  exit 1
fi

echo ""
if ! check_docker_compose; then
  exit 1
fi

echo ""
if ! ensure_env_file ".env" ".env.template"; then
  exit 1
fi

echo ""
show_main_menu
