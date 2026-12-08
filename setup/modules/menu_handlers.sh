#!/bin/bash
#
# The menu and direct commands share the same action handlers. Only inspect
# local settings here so the operator can browse without contacting Docker.

# Show the saved configuration and a next step appropriate to this checkout.
show_menu_context() {
  local mode
  msg menu_title "$PWD"
  if [[ ! -e config-stack.yml ]]; then
    msg menu_new
  elif [[ ! -f .env || -L .env || ! -f config-stack.yml || -L config-stack.yml ]]; then
    msg missing
  else
    mode="$(read_env_value TRAEFIK_MODE)"
    if [[ -z $mode ]] || ! grep -q 'TRAEFIK_IMAGE_VERSION' config-stack.yml; then
      msg legacy
      return
    fi
    msg menu_saved "$mode" "$(read_env_value TRAEFIK_IMAGE_NAME)" "$(read_env_value TRAEFIK_IMAGE_VERSION)"
    if [[ $(read_env_value CATAPP_ENABLED) == true ]]; then msg paused; fi
  fi
}

# Render each number from the same ordered list used to dispatch the action.
# Keep the entire menu available on first launch and after errors or cancellation.
show_main_menu() {
  local choice index action
  local -a actions=(exit setup update deploy rollback status logs dashboard cleanup adopt render network acme remove)
  while true; do
    show_menu_context
    for index in "${!actions[@]}"; do
      action=${actions[index]}
      case $action in
        exit) continue ;;
        setup|status|dashboard|remove) msg "group_$action" ;;
      esac
      printf '%3d) %s\n' "$index" "$(msg "menu_$action")"
    done
    msg menu_exit
    choice="$(ask menu_choice)" || return 0
    action=""
    case $choice in
      0|q|Q|exit) return 0 ;;
      '?'|help) action=help ;;
      install) choice=setup ;;
    esac

    # Compare against known values only. Never evaluate input as an array index.
    for index in "${!actions[@]}"; do
      if [[ $choice == "$index" || $choice == "${actions[index]}" ]]; then
        action=${actions[index]}
        break
      fi
    done
    if [[ -z $action ]]; then
      msg menu_invalid
      continue
    fi
    bash ./quick-start.sh "$action" || msg stopped
    # Keep the result visible on small terminals until the operator is ready.
    if [[ -t 0 ]]; then ask menu_return >/dev/null || return 0; fi
  done
}
