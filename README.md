# swarm_traefik

Reverse proxy, load balancer, and more for a Docker Swarm production environment using Traefik 3.

---

## 🔧 First Setup

### 📁 Environment and Configuration

```
# Copy ".env.template" to ".env".
cp .env.template .env

# Edit ".env" to match your environment.
vi .env

# Edit "config-stack.yml" if needed.
vi config-stack.yml
```

---

### 📂 Required Folders and Files

```
# Create the letsencrypt directory and initialize acme.json.
mkdir -p letsencrypt
echo "{}" > letsencrypt/acme.json
chmod 600 letsencrypt/acme.json
```

---

### 🌐 Create network (only needed once)

```
docker network create --driver overlay traefik
```

---

## 🚀 Deploy

```
# Deploy the stack (uses .env automatically via shell expansion).
docker stack deploy -c <(docker-compose -f config-stack.yml config) traefik
```

⚠️ **Note:** On the first start, it may take up to **10 minutes** for Let's Encrypt to issue the TLS certificate. During that time, timeouts are normal.

---

## 📁 Folder Structure (after setup)

```
swarm_traefik/
├── config-stack.yml
├── .env
├── .env.template
├── letsencrypt/
│   └── acme.json
└── README.md
```

