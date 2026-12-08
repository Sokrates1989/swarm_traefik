#!/bin/bash
#
# Update only the running controller. Swarm retains its previous spec and
# immutable image reference. Commit the new local pin only after acceptance.

# Resolve a GitHub stable release to an explicit v3 tag. Never deploy "latest".
latest_version() {
  local url
  url="$(curl -fsSL --proto '=https' --max-time 15 -o /dev/null -w '%{url_effective}' \
    https://github.com/traefik/traefik/releases/latest)" || return 1
  [[ $url == https://github.com/traefik/traefik/releases/tag/v* ]] || return 1
  valid_version "${url##*/}" || return 1
  printf '%s' "${url##*/}"
}

# Verify the previous spec still belongs to this transaction. Never toggle
# rollback twice when the orchestrator has already started or completed it.
restore_service() {
  local old=$1 new=$2 live state previous
  live="$(service_image)" || return 1
  state="$(update_state traefik_traefik)" || return 1
  if [[ $live != "$old" && $state != rollback_* ]]; then
    [[ ${live%@*} == "$new" ]] || return 1
    previous="$(docker service inspect traefik_traefik --format '{{if .PreviousSpec}}{{.PreviousSpec.TaskTemplate.ContainerSpec.Image}}{{end}}')" || return 1
    [[ $previous == "$old" ]] || return 1
    docker service rollback --detach=true traefik_traefik || return 1
  fi
  wait_service traefik_traefik "$old" rollback || return 1
  msg restored "$old"
}

# Revert the most recent image-only change, refusing unrelated service revisions.
revert_update() {
  local old new version
  load_config
  [[ -f .traefik-backups/last-update ]] || fail no_rollback
  { read -r old; read -r new; read -r version; } <.traefik-backups/last-update
  valid_version "$version" && [[ $new == "$TRAEFIK_IMAGE_NAME:$TRAEFIK_IMAGE_VERSION" ]] || fail no_rollback
  msg change "$new" "$old"
  confirm proceed || fail cancelled
  restore_service "$old" "$new" || fail rollback_failed
  set_env TRAEFIK_IMAGE_VERSION "$version"
  load_config
  verify_routes
}

# Select a release without changing the stack. Accept a typed tag as a
# shortcut and return an empty result for Back or end of input.
choose_version() {
  local choice
  while choice="$(ask request_version "$1")"; do
    case $choice in
      0|q|Q) return 0 ;;
      1|latest|'') printf 'latest'; return 0 ;;
      2)
        choice="$(ask version_tag)" || return 0
        case $choice in 0|q|Q|'') return 0 ;; esac ;;
    esac
    if valid_version "$choice"; then printf '%s' "$choice"; return 0; fi
    msg version_invalid >&2
  done
}

# On failed service update, convergence or HTTPS acceptance, recover the actual
# prior service reference. A failed rollback is reported separately for repair.
update_version() {
  local version=$1 old new state
  load_config
  render_stack >/dev/null
  old="$(service_image)"
  state="$(update_state traefik_traefik)"
  [[ $state =~ ^(none|completed|rollback_completed)$ && ${old%@*} == "$TRAEFIK_IMAGE_NAME:$TRAEFIK_IMAGE_VERSION" ]] || fail drift
  if [[ -z $version ]]; then
    version="$(choose_version "$old")"
    [[ -n $version ]] || return 0
  fi
  if [[ $version == latest ]]; then version="$(latest_version)" || fail release_failed; fi
  valid_version "$version" || fail invalid
  new="$TRAEFIK_IMAGE_NAME:$version"
  if [[ $new == "${old%@*}" ]]; then msg unchanged; return 0; fi
  msg change "$old" "$new"
  confirm proceed || fail cancelled
  wait_service traefik_traefik "$old" rollback || fail drift
  verify_routes
  backup_config
  printf '%s\n' "$old" "$new" "$TRAEFIK_IMAGE_VERSION" >"${backup:?}/update"
  msg updating
  if docker service update --detach=true --image "$new" --update-failure-action rollback \
      --update-order stop-first --update-parallelism 1 --update-monitor 30s traefik_traefik &&
      wait_service traefik_traefik "$new" && verify_routes; then
    set_env TRAEFIK_IMAGE_VERSION "$version"
    cp -- "$backup/update" "${work:?}/update"
    mv -f -- "$work/update" .traefik-backups/last-update
    msg updated "$(service_image)"
    return 0
  fi
  diagnose traefik_traefik
  restore_service "$old" "$new" || fail rollback_failed
  verify_routes || fail rollback_failed
  return 1
}
