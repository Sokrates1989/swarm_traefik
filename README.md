# swarm_traefik

Minimal production baseline for running Traefik 3 on Docker Swarm.

The default stack exposes only ports 80 and 443, redirects HTTP to HTTPS, and
uses the `traefik` overlay network for explicitly labelled application
services. The dashboard and insecure API are disabled, no demonstration
workloads are bundled, and all images use reviewed version tags.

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

# Set an absolute configuration path, reviewed image version, and ACME email.
vi .env
```

<br><br>

## 📂 Required Folders and Files

```bash
# Use the ROOT_PATH_CONFIG value from .env.
install -d -m 0700 /swarm/administration/traefik/config/letsencrypt
test -e /swarm/administration/traefik/config/letsencrypt/acme.json || \
  install -m 0600 /dev/null /swarm/administration/traefik/config/letsencrypt/acme.json
chmod 0600 /swarm/administration/traefik/config/letsencrypt/acme.json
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
# Verify the image, storage path, published ports, and controller settings.
docker compose --env-file .env -f config-stack.yml config

# Deploy only after the rendered config is correct.
docker compose --env-file .env -f config-stack.yml config |
  docker stack deploy -c - traefik
```

### HTTP Only (Behind SSL Terminator)
```bash
# This variant is only for a trusted upstream TLS terminator.
docker compose --env-file .env -f config-stack-no-https.yaml config

# Deploy only after the rendered config is correct.
docker compose --env-file .env -f config-stack-no-https.yaml config |
  docker stack deploy -c - traefik
```

<br>

## 📁 Folder Structure (after setup)

```
swarm_traefik/
├── .env
├── .env.template
├── .gitignore
├── config-stack-no-https.yaml
├── config-stack.yml
└── README.md
```

Persistent ACME state lives below
`$ROOT_PATH_CONFIG/letsencrypt/acme.json`, outside the repository checkout.

## Application Routing Contract

Application services are ignored unless they join the external `traefik`
network and set both `traefik.enable=true` and
`traefik.constraint-label=traefik-public`. Each routed service must also set an
explicit load-balancer port and router rule. TLS routers should use the `le`
certificate resolver.

## Security Boundary

Traefik requires the Docker API to discover Swarm services. The socket is
mounted with a read-only filesystem flag, but Docker API access remains a
high-trust capability; `:ro` does not make the API itself read-only. Run only a
reviewed Traefik image and restrict manager-node access accordingly. The
dashboard and insecure API stay disabled in both supplied stack variants.
Ambiguous encoded path delimiters and aliased request-header names are rejected
at each public entrypoint to avoid proxy/backend interpretation differences.

