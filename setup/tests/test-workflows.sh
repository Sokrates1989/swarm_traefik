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
export TRAEFIK_LANG=en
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
  'service ps '*) echo 'fixture tasks' ;;
  'service logs --tail 60 traefik_traefik') echo 'fixture logs' ;;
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

# A new checkout shows the entire menu before asking any setup questions.
# Neither help, invalid input nor EOF may create config or contact Docker.
[[ -x ./quick-start.sh ]]
./quick-start.sh </dev/null >menu 2>&1
for number in {0..13}; do grep -Eq "^[ ]*$number\\)" menu; done
grep -Fq '1) Install Traefik' menu
grep -Fq '2) Update Traefik' menu
printf 'invalid\n?\n0\n' | ./quick-start.sh >menu 2>&1
grep -q 'Unknown choice' menu
grep -q '^Usage:' menu
TRAEFIK_LANG=de ./quick-start.sh <<<q >menu 2>&1
grep -Fq '1) Traefik installieren' menu
[[ ! -e calls && ! -e .env && ! -e config-stack.yml ]]

# Start installation by number. A rejected browser check must leave the
# demos running and return control to the menu for status and logs.
printf '1\nhttps\n%s\nops@example.test\n\nexample.test\n\ny\ny\nn\n5\n6\n0\n' "$tmp/data" |
  ./quick-start.sh >menu 2>&1
grep -q 'Setup paused' menu
grep -q 'fixture tasks' menu
grep -q 'fixture logs' menu
bash quick-start.sh status | grep -q 'fixture tasks'
bash quick-start.sh logs | grep -q 'fixture logs'
[[ -e demos && -f $tmp/data/letsencrypt/acme.json ]]
printf '8\ny\ny\n0\n' | OWNER=other ./quick-start.sh >menu 2>&1
grep -q 'Cannot verify ownership' menu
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
# Exercise Back, a bad version, a cancelled exact version, and the default
# latest release. Only the last selection may reach docker service update.
updates="$(grep -c '^service update ' calls)"
printf '2\n0\n2\n2\nbroken\n2\n3.8.1\nn\n2\n\ny\n0\n' | ./quick-start.sh >menu 2>&1
grep -q 'Choose 1 for the latest release' menu
grep -q 'Target image:  traefik:3.8.1' menu
grep -q 'Local configuration .*traefik:v3.8.1' menu
[[ $(grep -c '^service update ' calls) == $((updates + 1)) ]]
grep -q '^TRAEFIK_IMAGE_VERSION=v3.8.1$' .env
printf '4\ny\n10\n11\n12\n13\nn\n0\n' | ./quick-start.sh >menu 2>&1
grep -q 'Confirmed previous service image' menu
grep -q '^Cancelled' menu
if grep -q 'Action stopped' menu; then exit 1; fi
grep -q '^services:' menu
grep -q 'Remove the entire traefik stack' menu
grep -q '^TRAEFIK_IMAGE_VERSION=3.7.12$' .env
grep -q '@sha256:old' live
if grep -Eq '^stack rm|--prune' calls; then exit 1; fi

# A legacy upstream deployment must retain the trusted proxy, omit demo
# services and avoid ACME entirely when adopting the new template.
printf 'TRAEFIK_DASHBOARD_URL=old.example.test\n' >.env
printf '      - --entrypoints.http.forwardedHeaders.trustedIPs=192.0.2.1/32\n' >config-stack.yml
printf '9\ny\n\n\n\ny\ny\nn\n3\ny\n7\ny\nadmin.example.test\n0\n' |
  ./quick-start.sh >menu 2>&1
grep -q 'Existing custom stack detected' menu
grep -q '^TRAEFIK_DASHBOARD_ENABLED=true' .env
if grep -q 'Action stopped' menu; then exit 1; fi
grep -q '^TRAEFIK_MODE=http$' .env
grep -q '^TRAEFIK_IMAGE_VERSION=v3.8.1$' .env
grep -q '^TRUSTED_PROXY_CIDR=192.0.2.1/32$' .env
[[ ! -e demos ]]
printf 'PASS: interactive menu, setup, status, logs, dashboard, cleanup, updates, rollback and proxy adoption.\n'
