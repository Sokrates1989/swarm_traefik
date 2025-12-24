#!/bin/bash

# Guard: prevent loading this module multiple times
if [[ -n "${TRAEFIK_MENU_HANDLERS_LOADED:-}" ]]; then
  return
fi

# show_main_menu
# Main interactive menu loop.
show_main_menu() {
  local stack_name="traefik"

  while true; do
    echo "Choose an option:"
    echo "1) Deploy (HTTPS)"
    echo "2) Deploy (HTTP only)"
    echo "3) Show stack status"
    echo "4) View service logs"
    echo "5) Remove stack"
    echo "6) Ensure letsencrypt/acme.json"
    echo "7) Ensure overlay network 'traefik' exists"
    echo "8) Exit"
    echo ""

    read -p "Your choice (1-8): " choice

    case "$choice" in
      1)
        ensure_letsencrypt_files || true
        deploy_stack "$stack_name" "config-stack.yml" ".env"
        ;;
      2)
        deploy_stack "$stack_name" "config-stack-no-https.yaml" ".env"
        ;;
      3)
        echo ""
        docker stack services "$stack_name" 2>/dev/null || echo "Stack not found or not running"
        ;;
      4)
        echo ""
        echo "Service Logs"
        echo "1) traefik"
        echo "2) catapp"
        echo "3) catapp_subdomain"
        echo "4) All (tail)"
        echo "5) Back"
        echo ""
        read -p "Select (1-5): " log_choice
        case "$log_choice" in
          1) docker service logs -f "${stack_name}_traefik" ;;
          2) docker service logs -f "${stack_name}_catapp" ;;
          3) docker service logs -f "${stack_name}_catapp_subdomain" ;;
          4)
            services=$(docker service ls --filter "label=com.docker.stack.namespace=${stack_name}" --format '{{.Name}}' 2>/dev/null)
            if [ -z "$services" ]; then
              echo "No services found for stack: $stack_name"
            else
              for svc in $services; do
                echo ""
                echo "===== $svc ====="
                docker service logs --tail 50 "$svc" 2>/dev/null || true
              done
            fi
            ;;
          5) ;;
          *) echo "Invalid choice" ;;
        esac
        ;;
      5)
        remove_stack "$stack_name"
        ;;
      6)
        ensure_letsencrypt_files
        ;;
      7)
        echo ""
        docker network inspect traefik >/dev/null 2>&1
        if [ $? -eq 0 ]; then
          echo "✅ Network 'traefik' exists"
        else
          read -p "Create overlay network 'traefik' now? (Y/n): " create_net
          if [[ ! "$create_net" =~ ^[Nn]$ ]]; then
            docker network create --driver overlay traefik
          fi
        fi
        ;;
      8)
        echo "Goodbye!"
        exit 0
        ;;
      *)
        echo "Invalid choice"
        ;;
    esac

    echo ""
  done
}

TRAEFIK_MENU_HANDLERS_LOADED=1
