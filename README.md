# swarm_traefik
Reverse Proxy, loadbalancer and more for docker swarm production environment

# First Setup.
Edit docker-compose.yml to match your paths and needs.

Create required folders and files of volumes:
touch acme.json
mkdir letsencrypt
mkdir traefik-public-certificates
chmod 600 acme.json
