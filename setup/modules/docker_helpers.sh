#!/bin/bash

# Guard: prevent loading this module multiple times
if [[ -n "${TRAEFIK_DOCKER_HELPERS_LOADED:-}" ]]; then
  return
fi

# check_docker_swarm
# Verifies Docker is installed, running, and Swarm is active.
check_docker_swarm() {
  echo "🔍 Checking Docker Swarm..."

  if ! command -v docker &> /dev/null; then
    echo "❌ Docker is not installed!"
    return 1
  fi

  if ! docker info &> /dev/null; then
    echo "❌ Docker daemon is not running!"
    return 1
  fi

  local swarm_status
  swarm_status=$(docker info --format '{{.Swarm.LocalNodeState}}' 2>/dev/null)
  if [ "$swarm_status" != "active" ]; then
    echo "❌ Docker Swarm is not active!"
    echo "   Initialize with: docker swarm init"
    return 1
  fi

  echo "✅ Docker Swarm is active"
  return 0
}

# check_docker_compose
# Verifies either docker-compose (v1) or docker compose (v2 plugin) is available.
check_docker_compose() {
  echo "🔍 Checking Docker Compose..."

  if command -v docker-compose &> /dev/null; then
    echo "✅ docker-compose is available"
    return 0
  fi

  if docker compose version &> /dev/null; then
    echo "✅ docker compose is available"
    return 0
  fi

  echo "❌ Docker Compose is not available!"
  echo "📥 Please install a current Docker version with Compose plugin"
  return 1
}

TRAEFIK_DOCKER_HELPERS_LOADED=1
