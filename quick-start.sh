#!/bin/bash
#
# Manage this checkout's Traefik stack. Each menu action runs in a fresh
# process so failed deployments stop immediately without closing the menu.
set -euo pipefail
umask 077
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
for module in ui config_builder docker_helpers deploy-stack wizard update menu_handlers; do
  # shellcheck source=/dev/null
  source "setup/modules/$module.sh"
done

action=${1:-menu}
case $action in
  help|-h|--help) msg usage; exit 0 ;;
  install) action=setup ;;
  menu) show_main_menu; exit 0 ;;
esac

# Browsing the menu and help must not require a writable checkout or Docker.
work="$(mktemp -d .traefik-tmp.XXXXXXXX)"
trap 'rm -rf -- "$work"' EXIT
if [[ $action == render ]]; then load_config; render_stack; exit 0; fi
check_manager
case $action in
  setup|adopt) setup_wizard "$action" ;;
  deploy) load_config; confirm_target; deploy_stack; verify_routes ;;
  update) update_version "${2:-}" ;;
  rollback) revert_update ;;
  dashboard) load_config; confirm_target; configure_dashboard; deploy_stack; verify_routes ;;
  cleanup) load_config; confirm_target; finish_setup ;;
  status) docker stack services traefik; docker service ps traefik_traefik ;;
  logs) docker service logs --tail 60 traefik_traefik ;;
  network) ensure_network ;;
  acme) load_config; ensure_letsencrypt_files ;;
  remove)
    if confirm remove; then docker stack rm traefik; else msg cancelled; fi ;;
  *) msg usage >&2; exit 2 ;;
esac
