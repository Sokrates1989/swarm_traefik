#!/bin/bash
#
# Operate only on a local Swarm manager. Bind mounts and ACME files are local.

# Check manager access and identify the actual target before asking for consent.
check_manager() {
  local context endpoint
  context="$(docker context show)"
  endpoint="$(docker context inspect "$context" --format '{{.Endpoints.docker.Host}}')"
  [[ ${DOCKER_HOST:-$endpoint} == unix://* && $endpoint == unix://* ]] || fail manager
  [[ $(docker info --format '{{.Swarm.LocalNodeState}} {{.Swarm.ControlAvailable}}') == 'active true' ]] || fail manager
  msg target "$context" "$(docker info --format '{{.Name}}')" "$PWD"
}

# Confirm the current site's target and mode before changing Swarm state.
confirm_target() {
  msg summary "$TRAEFIK_MODE" "$TRAEFIK_IMAGE_NAME" "$TRAEFIK_IMAGE_VERSION"
  confirm proceed || fail cancelled
}

# Refuse to reuse a local bridge with the same name as the public network.
ensure_network() {
  if ! docker network inspect traefik >/dev/null 2>&1; then
    docker network create --driver overlay traefik
  fi
  [[ $(docker network inspect traefik --format '{{.Driver}} {{.Scope}}') == 'overlay swarm' ]] || fail network_error
}

# Print the deployed image reference including the digest when supplied.
service_image() {
  docker service inspect traefik_traefik --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}'
}

# Return the update state, including rollback states that must not count as success.
update_state() {
  docker service inspect "$1" --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{else}}none{{end}}'
}

# Wait up to three minutes for a nonzero, complete rollout of the expected
# image. During rollback, only the previous reference is acceptable.
wait_service() {
  local name=$1 expected=${2:-} phase=${3:-deploy} state replicas image
  local deadline=$((SECONDS + 180))
  while (( SECONDS < deadline )); do
    state="$(update_state "$name")" || return 1
    case $state in
      paused|rollback_paused) return 1 ;;
      rollback_started|rollback_completed)
        [[ $phase == rollback ]] || return 1 ;;
    esac
    replicas="$(docker service ls --filter "name=$name" --format '{{.Name}} {{.Replicas}}' |
      awk -v name="$name" '$1 == name {print $2}')" || return 1
    if [[ $state =~ ^(none|completed|rollback_completed)$ && $replicas =~ ^([1-9][0-9]*)/([1-9][0-9]*)$ &&
          ${BASH_REMATCH[1]} == "${BASH_REMATCH[2]}" ]]; then
      if [[ -z $expected ]]; then return 0; fi
      image="$(service_image)" || return 1
      if [[ $image == "$expected" || ${image%@*} == "$expected" ]]; then
        [[ -n $(docker ps -q --filter label=com.docker.swarm.service.name=traefik_traefik --filter health=healthy) ]] && return 0
      fi
    fi
    sleep 3
  done
  return 1
}

# Show the scheduler's failure evidence without dumping environment or credentials.
diagnose() {
  docker service ps "$1" --no-trunc >&2 || true
  msg failed "$1" >&2
}
