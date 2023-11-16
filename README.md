# swarm_traefik
Reverse Proxy, loadbalancer and more for docker swarm production environment

# First Setup
## Env
Copy ".env.template" to ".env".
Edit docker-compose.yml and .env to match your paths and needs.

## Create required folders and files of volumes
touch acme.json
chmod 600 acme.json

(make sure these folders exist where acme.json was created)
mkdir letsencrypt
mkdir traefik-public-certificates

# Deploy using .env from docker compose
docker stack deploy -c <(docker-compose config) stack-name-here
https://github.com/moby/moby/issues/29133
