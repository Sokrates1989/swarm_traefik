#!/usr/bin/env bash
#
# Stub only the external effects of Swarm, credentials and HTTPS. Use the
# actual Docker stack parser for every configuration under test.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.."
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export REAL_DOCKER
REAL_DOCKER="$(command -v docker)"
unset DOCKER_HOST
mkdir "$tmp/bin" "$tmp/site"
cp -R setup quick-start.sh ./*.template "$tmp/site/"
cd "$tmp/site"
export PATH="$tmp/bin:$PATH"
cat >"$tmp/bin/docker" <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$*" >>calls
case "$*" in
  'context show') echo local ;;
  'context inspect '*) echo unix:///var/run/docker.sock ;;
  'info '*ControlAvailable*) echo 'active true' ;;
  'info '*) echo fixture ;;
  'stack config '*) exec "$REAL_DOCKER" "$@" ;;
  'network inspect '*) echo 'overlay swarm' ;;
  'secret create '*) cat >/dev/null ;;
  'secret inspect '*) ;;
  'stack deploy '*)
    printf '%s:%s@sha256:old\n' "$TRAEFIK_IMAGE_NAME" "$TRAEFIK_IMAGE_VERSION" >live
    echo completed >state
    if [[ $CATAPP_ENABLED == true ]]; then touch demos; fi ;;
  'stack services '*) echo traefik_traefik; if [[ -e demos ]]; then echo traefik_catapp; fi ;;
  'service inspect '*UpdateStatus*) cat state ;;
  'service inspect '*PreviousSpec*) cat previous ;;
  'service inspect '*Labels*) echo "traefik ${OWNER:-catapp}" ;;
  'service inspect '*) cat live ;;
  'service ls --format '*)
    if [[ -e demos ]]; then printf 'traefik_catapp\ntraefik_catapp_subdomain\n'; fi ;;
  'service ls '*) printf 'traefik_traefik 1/1\ntraefik_catapp 1/1\ntraefik_catapp_subdomain 1/1\n' ;;
  'ps -q '*) echo healthy ;;
  'service rm traefik_catapp traefik_catapp_subdomain') rm demos ;;
  'service ps '*) ;;
  'service update '*)
    cp live previous
    if [[ ${FAULT:-} == automatic ]]; then echo rollback_completed >state; exit 0; fi
    echo "$5@sha256:new" >live
    echo completed >state ;;
  'service rollback '*) cp previous live; echo rollback_completed >state ;;
  *) exit 99 ;;
esac
STUB
cat >"$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -eu
if [[ ${!#} == *releases/latest ]]; then echo https://github.com/traefik/traefik/releases/tag/v3.8.1; exit; fi
while [[ $1 != -D ]]; do shift; done
headers=$2
: >"$headers"
case ${!#} in
  */dashboard/|*/api/overview) echo 'WWW-Authenticate: Basic realm="test"' >"$headers"; echo 401 ;;
  */health)
    if [[ ${FAULT:-} == smoke && $(cat live) == *@sha256:new ]]; then echo 503; else echo 200; fi ;;
  *)
    if [[ -e demos ]]; then
      kind=host
      if [[ ${!#} == */catapp/ ]]; then kind=path; fi
      echo "X-Traefik-Setup: $kind" >"$headers"
      echo 200
    else echo 404; fi ;;
esac
STUB
printf '#!/bin/sh\necho admin:fixture\n' >"$tmp/bin/htpasswd"
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/sleep"
chmod +x "$tmp"/bin/*

# Stop before cleanup if the operator cannot see both routes.
if printf 'https\n%s\nops@example.test\n\nexample.test\n\ny\ny\nn\n' "$tmp/data" | bash quick-start.sh setup; then exit 1; fi
[[ -e demos && -f $tmp/data/letsencrypt/acme.json ]]
if printf 'y\ny\n' | OWNER=other bash quick-start.sh cleanup; then exit 1; fi
[[ -e demos ]]
if grep -q '^service rm ' calls; then exit 1; fi
printf 'preserve' >"$tmp/data/letsencrypt/acme.json"
printf 'y\ny\ny\nadmin.example.test\ny\ny\n' | bash quick-start.sh setup
[[ ! -e demos && $(cat "$tmp/data/letsencrypt/acme.json") == preserve ]]
grep -q '^TRAEFIK_DASHBOARD_ENABLED=true' .env
if grep -Eq '^(CATAPP_ENABLED|DOMAIN|CATAPP_URL)=|admin:fixture' .env; then exit 1; fi
sed -i 's|^SMOKE_URL=.*|SMOKE_URL=https://app.example.test/health|' .env
cp .env before
for fault in automatic smoke; do
  if FAULT="$fault" bash quick-start.sh update 3.8.1 <<<y; then exit 1; fi
  cmp before .env
  grep -q '@sha256:old' live
done
[[ $(grep -c '^service rollback ' calls) == 1 ]]
bash quick-start.sh update latest <<<y
grep -q '^TRAEFIK_IMAGE_VERSION=v3.8.1$' .env
bash quick-start.sh rollback <<<y
grep -q '^TRAEFIK_IMAGE_VERSION=3.7.12$' .env
grep -q '@sha256:old' live
if grep -Eq '^stack rm|--prune' calls; then exit 1; fi

# A legacy upstream deployment must retain the trusted proxy, omit demo
# services and avoid ACME entirely when adopting the new template.
printf 'TRAEFIK_DASHBOARD_URL=old.example.test\n' >.env
printf '      - --entrypoints.http.forwardedHeaders.trustedIPs=192.0.2.1/32\n' >config-stack.yml
printf 'y\n\n\n\ny\ny\nn\n' | bash quick-start.sh adopt
grep -q '^TRAEFIK_MODE=http$' .env
grep -q '^TRAEFIK_IMAGE_VERSION=v3.8.1$' .env
grep -q '^TRUSTED_PROXY_CIDR=192.0.2.1/32$' .env
[[ ! -e demos ]]
printf 'PASS: setup, pause, dashboard, cleanup, automatic and manual rollback, proxy adoption.\n'
