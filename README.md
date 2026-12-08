# Traefik 3 on Docker Swarm

On the Linux Swarm manager, run this from the checkout.

```bash
./quick-start.sh
```

The executable opens the full menu immediately. Choose a number and follow
the prompts. In a terminal, press Enter after an action to return to the menu.
Choose **0** to exit or **?** to see optional command shortcuts. Use one
checkout per Swarm. The stack is `traefik` and its controller is `traefik_traefik`.

| Choose | What you can do |
| --- | --- |
| **1** | Install Traefik or resume a paused Catapp test. |
| **2** | Update Traefik. Choose the latest stable release or enter a version. |
| **3** | Deploy the saved configuration. |
| **4** | Roll back the previous version update. |
| **5** / **6** | Check service status and tasks / read the last 60 log lines. |
| **7** / **8** | Configure dashboard access / remove Catapp and retest. |
| **9** | Adopt the templates for an existing installation. |
| **10** | Preview the effective stack before deploying. |
| **11** / **12** | Check or create the overlay network / prepare HTTPS certificate storage. |
| **13** | Remove the entire stack after confirmation. This interrupts ingress. |

Use `TRAEFIK_LANG=de ./quick-start.sh` for German. The same operations are
available as optional shortcuts such as `bash quick-start.sh status` and
`bash quick-start.sh logs`. The PowerShell launcher forwards arguments to
Bash and requires Bash and Docker in the same Linux manager environment.

**Existing installation?** Before the first pull that removes the tracked
`config-stack.yml`, back up the entire checkout privately, including ignored files,
and preserve the live stack separately. Resolve any local Git changes before
fast-forwarding. Keep the existing `.env`, restore the live YAML as the ignored
`config-stack.yml` and verify both against your backup. See
[Adopt or refresh templates](#adopt-or-refresh-templates) before deploying.
A Git update alone leaves running services unchanged.

## First setup

Use an active, schedulable Swarm manager with the local Docker socket, Bash 4+,
Git, curl, a current Docker CLI with `docker stack` and standard Linux utilities.
The script uses the Swarm parser directly. No Compose plugin is required.
For a brand-new single-node Swarm, first review `docker info` and initialize
with `docker swarm init` if needed. Do not initialize a second Swarm on a worker.

| Mode | DNS, firewall and certificates |
| --- | --- |
| `https` | Point A and, where supported, AAAA records at the manager. Allow inbound TCP 80 and 443. Traefik redirects HTTP to HTTPS and uses the `le` TLS challenge on 443. Supply an ACME contact and absolute storage root. |
| `http` | Point DNS at the upstream TLS proxy. Terminate HTTPS for every public hostname there. Forward the original Host, path and X-Forwarded-Proto to the manager on port 80. Restrict that port to the proxy at the firewall and provide its source CIDR, preferably a single /32 or /128. Forwarded-header trust alone does not restrict access. |

Use a manager that can resolve and reach its public hosts. Reserve two hostnames
and the `/catapp/` path for temporary public tests. Avoid conflicts with existing
application routers. If a proxy is upstream, preserve the `X-Traefik-Setup`
response header. Remove stale AAAA records when IPv6 is unavailable.

```bash
git clone https://github.com/Sokrates1989/swarm_traefik.git traefik
cd traefik
./quick-start.sh
```

1. Select **1**. Choose the TLS mode, confirm storage or proxy settings and review the pinned
   image version. Give the wizard bare hostnames without a scheme, port or path.
   It copies [env.template](env.template) to `.env` and the selected
   [HTTPS](config-stack.yml.template) or [HTTP](config-stack-no-https.yaml.template)
   template to `config-stack.yml`. Only these two ignored files hold site settings.
2. Confirm the Docker target. The wizard prepares the external `traefik` overlay
   and, for direct TLS, `$ROOT_PATH_CONFIG/letsencrypt/acme.json` with mode 0600.
   It deploys Traefik and both temporary services, checks convergence and probes
   `https://example.com/catapp/` and `https://catapp.example.com/` using your hosts.
   Each probe checks the response status, TLS certificate and route-specific header.
3. Open both printed links and confirm you see Catapp. On failure check DNS,
   certificates, proxy routing and the logs under **6**. Edit `.env` if
   needed and select **1** again. **Paused tests may remain publicly accessible.**
4. Optionally [configure the dashboard](#public-dashboard). After confirming
   cleanup the wizard verifies service ownership, removes the two demo services
   and their three environment keys, redeploys, checks controller health and
   confirms the two test headers have disappeared. It also checks any configured
   dashboard and application URL. An existing site may serve its own page again.
5. To abandon a paused test, choose **8**. Keep the DNS
   records until the final HTTPS checks complete. If DNS is broken, inspect
   **5** to distinguish service removal from a failed public recheck.

## Public dashboard

The dashboard defaults to off. To enable it later or rotate credentials, choose
**7**. Install `htpasswd` first on Ubuntu with
`sudo apt install apache2-utils`. Use a dedicated hostname with valid public
DNS. For upstream TLS, enforce HTTPS at the proxy, preserve Authorization and
forward both `/dashboard/` and `/api/` over a trusted private network. The
HTTP overlay also limits requests by the proxy's source address.

Set the `admin` password at the terminal prompt. The bcrypt file goes into
a versioned Swarm secret. Only its name goes into `.env`. Traefik routes both
paths to `api@internal` through Basic Auth. The wizard expects an unauthenticated
401 challenge on the dashboard and API. Sign in at the printed URL, including
the trailing slash. Port 8080 is never published. To disable access, set
`TRAEFIK_DASHBOARD_ENABLED=false` and deploy. Retain the previous secret until
the rollback window closes. Review [Traefik dashboard security](https://doc.traefik.io/traefik/reference/install-configuration/api-dashboard/)
and [Basic Auth](https://doc.traefik.io/traefik/reference/routing-configuration/http/middlewares/basicauth/).

## Update Traefik and roll back

Git updates the tooling. The image pin in `.env` determines the running release.
Review the [latest stable release](https://github.com/traefik/traefik/releases/latest)
and [v3 migration notes](https://doc.traefik.io/traefik/migrate/v3/) first.
Set `SMOKE_URL` to a stable, unauthenticated HTTPS application endpoint that
returns 2xx without redirects. Without it, a production site with the dashboard
off checks only Swarm convergence and local Traefik health.

In the main menu, choose **5** to check the running service and **10** to
preview the configuration. Choose **2** to start the update.

- Press **Enter** or choose **1** to resolve the latest stable release.
  The wizard shows the exact v3 tag before asking for confirmation.
- Choose **2** to enter a specific stable tag such as `3.7.12` or `v3.7.12`.
- Choose **0** to go back without updating.

The updater accepts stable v3 releases only and saves a specific tag. A
different major version requires a separate compatibility review.

The updater checks that the current service matches the local pin, saves the
old image reference and local files under `.traefik-backups/`, then changes
only the controller with `docker service update`. Host ports require stop-first
updates, so a single manager may briefly interrupt traffic. Swarm monitors each
update for 30 seconds and initiates rollback on task failures. The helper waits
up to three minutes for convergence and runs the configured HTTPS checks.
If they fail it requests rollback when needed and verifies the previous image.
It writes the new local pin only after success. No stack removal is needed.

To undo the last successful version change, choose **4** before making any
other service edits. Then check **5** for status and **6** for logs.

[Swarm rollback](https://docs.docker.com/reference/cli/docker/service/update/)
retains a single previous service specification. The helper refuses to roll
back an unrelated image. If interrupted or recovery fails, inspect
`docker service ps --no-trunc traefik_traefik` and
`docker service inspect --format '{{.Spec.TaskTemplate.ContainerSpec.Image}} {{json .UpdateStatus}}' traefik_traefik`.
Compare with the printed backup's `update` file and reconcile the local pin
before redeploying. Avoid overlapping deployments. Review logs and a real
application from outside the network after each rollout.

## Adopt or refresh templates

Keep site customization in `.env` and `config-stack.yml`. After the initial
transition, `git pull --ff-only` updates tracked defaults and scripts without
overwriting either local file. Keep backups private and off the server too.

- To preserve custom YAML, compare it with the matching tracked template and
  merge applicable changes locally. Add new settings from `env.template` as
  needed. Use simple `KEY=value` lines, one per setting. The helper exports
  only the documented keys and never sources `.env`.
- Option **9** replaces the local YAML with the selected baseline
  **after confirmation and backup**. It suggests existing storage, contact
  and trusted-proxy settings when recognized. Verify them. For an unpinned
  installation it suggests resolving the latest stable v3 release. It skips Catapp
  and disables the old dashboard. It offers protected dashboard setup after
  deployment. Review custom routers, ports, logging, placement and middleware
  before using this option. Decline the deployment prompt to inspect or edit
  the new local files first.
- Option **10** shows the effective stack, including optional
  [overlays](setup/stacks). Review it privately. Choose **3**
  for configuration changes. This preserves unrelated services and checks
  the configured routes. The automatic application check rollback applies
  to `update`. For a bad configuration restore both private files from the
  same backup, inspect the render and deploy the reviewed configuration again.

## Routing, storage and security

Application services join the external `traefik` overlay. Set deploy labels
`traefik.enable=true`, `traefik.constraint-label=traefik-public` and
`traefik.swarm.network=traefik`. Declare each router's host, entrypoint,
service and target container port. Use `https` with resolver `le` for direct
TLS, or `http` behind the TLS terminator. The templates reject ambiguous
encoded delimiters and aliased header names. The Docker socket is a high-trust
capability even when mounted read-only. Restrict manager access.

The global service runs on eligible managers. These direct TLS instructions
assume a single active certificate writer. Do not share an ACME JSON file
among multiple Traefik processes. For multiple managers, design certificate
distribution and placement separately or use upstream TLS. Back up
`letsencrypt/` securely and restore it to the same storage root with the
original permissions before starting the controller. Git and service
rollback do not back up or restore certificates.

## Offline checks

Run these in a Linux checkout with the Docker CLI. They use disposable
directories, the real Swarm renderer, and simulated Docker and HTTPS operations.
They require no live Swarm, credentials or public DNS.

```bash
bash test-stack-config.sh
bash setup/tests/test-workflows.sh
```
