#!/bin/bash
#
# Offer first-run setup or the day-to-day operations for this checkout.

# Keep failed actions recoverable and allow an operator to quit on EOF.
show_main_menu() {
  local choice command
  if [[ ! -e .env && ! -e config-stack.yml ]]; then
    if confirm first; then bash ./quick-start.sh setup || msg stopped; fi
  fi
  while true; do
    if [[ -f .env ]]; then
      msg summary "$(read_env_value TRAEFIK_MODE)" "$(read_env_value TRAEFIK_IMAGE_NAME)" "$(read_env_value TRAEFIK_IMAGE_VERSION)"
    fi
    choice="$(ask menu)" || return 0
    case $choice in
      1) command=setup ;;
      2) command=deploy ;;
      3) command=update ;;
      4) command=rollback ;;
      5) command=status ;;
      6) command=logs ;;
      7) command=dashboard ;;
      8) command=cleanup ;;
      9) command=adopt ;;
      network|acme|remove|render) command=$choice ;;
      0|q|Q) return 0 ;;
      *) msg usage; continue ;;
    esac
    bash ./quick-start.sh "$command" || msg stopped
  done
}
