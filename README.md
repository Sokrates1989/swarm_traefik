# swarm_traefik
Reverse Proxy, loadbalancer and more for docker swarm production environment

# First Setup
### Env and docker-compose
#### 
```bash
# Copy ".env.template" to ".env".
cp .env.template .env


## Edit docker-compose.yml and .env to match your paths and needs.

# Edit ".env".
vi .env

# Edit "docker-compose.yml".
vi docker-compose.yml
```

### Create required folders and files

```bash
# Create acme.json and set access permissions (600 required).
touch acme.json
chmod 600 acme.json

# Make sure these folders exist where acme.json was created.
# Not needed, if you do this in the root directory of this repo (RECOMMENDED).
mkdir letsencrypt
mkdir traefik-public-certificates
```

### Network

```bash
docker network create --driver overlay traefik
```


# Deploy

[Deploy service on swarm using .env via docker compose](https://github.com/moby/moby/issues/29133)

### Default (Standalone - Encryption)
```bash
docker stack deploy -c <(docker-compose -f config-stack.yml config) traefik
# Wait about 10 minutes after first deployment for traefik to handle tls and setup.
```

### HTTP Only (Behind SSL Terminator)
```bash
docker stack deploy -c <(docker-compose -f config-stack-no-https.yml config) traefik
```
