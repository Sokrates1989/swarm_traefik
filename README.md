# swarm_traefik

Reverse proxy, load balancer, and more for a Docker Swarm production environment using Traefik 3.

## 📚 Table of Contents

1. [🔧 First Setup](#-first-setup)
   - [📁 Environment and Configuration](#-environment-and-configuration)
   - [📂 Required Folders and Files](#-required-folders-and-files)
   - [🌐 Create network (only needed once)](#-create-network-only-needed-once)
2. [🚀 Deploy](#-deploy)
   - [Default (Standalone - Encryption)](#default-standalone---encryption)
   - [HTTP Only (Behind SSL Terminator)](#http-only-behind-ssl-terminator)
3. [📁 Folder Structure (after setup)](#-folder-structure-after-setup)

<br><br>

# 🔧 First Setup

## 📁 Environment and Configuration

```bash
# Copy ".env.template" to ".env".
cp .env.template .env

# Edit ".env" to match your environment.
vi .env

# Edit "config-stack.yml" if needed.
vi config-stack.yml
```

<br><br>

## 📂 Required Folders and Files

```bash
# Create the letsencrypt directory and initialize acme.json.
rm -r letsencrypt
mkdir -p letsencrypt
echo "{}" > letsencrypt/acme.json
chmod 600 letsencrypt/acme.json
```

<br><br>

## 🌐 Create network (only needed once)

```bash
docker network create --driver overlay traefik
```

<br><br>

# 🚀 Deploy

[Deploy service on swarm using .env via docker compose](https://github.com/moby/moby/issues/29133)

### Default (Standalone - Encryption)
```bash
set -a
. ./.env
set +a

# Verify that rendered paths, hostnames, labels, and stack-specific names come from this repository's .env.
docker-compose --env-file .env -f config-stack.yml config

# Deploy only after the rendered config is correct.
docker stack deploy -c <(docker-compose --env-file .env -f config-stack.yml config) traefik
# Wait about 10 minutes after first deployment for traefik to handle tls and setup.
```

### HTTP Only (Behind SSL Terminator)
```bash
set -a
. ./.env
set +a

# Verify that rendered paths, hostnames, labels, and stack-specific names come from this repository's .env.
docker-compose --env-file .env -f config-stack-no-https.yml config

# Deploy only after the rendered config is correct.
docker stack deploy -c <(docker-compose --env-file .env -f config-stack-no-https.yml config) traefik
```

<br>

## 📁 Folder Structure (after setup)

```
swarm_traefik/
├── letsencrypt/
│   └── acme.json
├── .env
├── .env.template
├── .gitignore
├── config-stack-no-https.yml
├── config-stack.yml
└── README.md
```

