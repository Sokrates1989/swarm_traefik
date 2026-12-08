#!/usr/bin/env bash
#
# Exercise the real Swarm renderer in disposable checkouts without a daemon.
# Literal Traefik backticks and the non-execution fixture are intentional.
# shellcheck disable=SC2016
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
root=$PWD
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

# Assert parity between locale keys and their argument lists.
for locale in en de; do
  sed -E 's/=[^%]*/=/; s/%s[^%]*/%s/g' "setup/i18n/$locale.txt" | sort >"$tmp/$locale"
done
diff -u "$tmp/en" "$tmp/de"
TRAEFIK_LANG=fr bash quick-start.sh help | grep -q '^Usage'
TRAEFIK_LANG=de bash quick-start.sh help | grep -q '^Aufruf'

# Never consume operator files or inherited variables from the other site.
export TRAEFIK_IMAGE_VERSION=9.9.9 TRAEFIK_MODE=foreign ROOT_PATH_CONFIG=/foreign
export DOMAIN=foreign.test TRAEFIK_DASHBOARD_ENABLED=true CATAPP_ENABLED=false
for mode in https http; do
  cd "$root"
  mkdir "$tmp/$mode"
  cp -R setup quick-start.sh ./*.template "$tmp/$mode/"
  cd "$tmp/$mode"
  template=config-stack.yml.template
  if [[ $mode == http ]]; then template=config-stack-no-https.yaml.template; fi
  cp "$template" config-stack.yml
  sed -e "s/^TRAEFIK_MODE=.*/TRAEFIK_MODE=$mode/" \
      -e 's|^TRUSTED_PROXY_CIDR=.*|TRUSTED_PROXY_CIDR=192.0.2.1/32|' \
      -e 's|^ROOT_PATH_CONFIG=.*|ROOT_PATH_CONFIG=/tmp/fixture|' \
      -e 's/CHANGE_ME/operator@example.test/' env.template >.env
  if [[ $mode == http ]]; then sed -i 's/^TRAEFIK_IMAGE_VERSION=.*/TRAEFIK_IMAGE_VERSION=3.7.11/' .env; fi
  printf '%s\n' 'OTHER=$(touch executed)' >>.env
  bash quick-start.sh render >demo
  [[ ! -e executed ]]
  grep -Fq 'Host(`example.com`) && (Path(`/catapp`)' demo
  grep -Fq 'Host(`catapp.example.com`)' demo
  [[ $(grep -c 'image: mikesir87/cats:1.0' demo) == 2 ]]
  [[ $(grep -c 'loadbalancer.server.port: "5000"' demo) == 2 ]]
  grep -q 'catapp-strip.stripprefix.prefixes: /catapp' demo
  grep -q "catapp-host.entrypoints: $mode" demo
  grep -q -- '--api.dashboard=false' demo
  if [[ $mode == https ]]; then
    grep -q 'certificatesresolvers.le.acme.email=operator@example.test' demo
    grep -q 'source: /tmp/fixture/letsencrypt' demo
    grep -q 'entrypoints.http.http.redirections.entrypoint.to=https' demo
    grep -q 'entrypoints.https.http.aliasheadersstrategy=reject' demo
    grep -q 'entrypoints.https.http.encodedcharacters.allowencodedslash=false' demo
    grep -q 'catapp-host.tls.certresolver: le' demo
  else
    grep -q 'trustedips=192.0.2.1/32' demo
    if grep -Eq 'certresolver|published: 443' demo; then exit 1; fi
  fi
  sed -i -e '/^CATAPP_ENABLED=/d' -e '/^DOMAIN=/d' -e '/^CATAPP_URL=/d' .env
  bash quick-start.sh render >production
  grep -Fq "image: traefik:$(sed -n 's/^TRAEFIK_IMAGE_VERSION=//p' .env)" production
  grep -q 'failure_action: rollback' production
  grep -q 'read_only: true' production
  grep -q -- '--ping=true' production
  [[ $(grep -c 'image:' production) == 1 ]]
  if grep -Eiq 'api\.(dashboard|insecure)=true|entrypoints\.bolt|catapp|:latest|api@internal|foreign' production; then exit 1; fi
  sed -i -e 's/^TRAEFIK_DASHBOARD_ENABLED=.*/TRAEFIK_DASHBOARD_ENABLED=true/' \
    -e 's/^TRAEFIK_DASHBOARD_URL=.*/TRAEFIK_DASHBOARD_URL=admin.example.test/' .env
  if bash quick-start.sh render >/dev/null 2>&1; then exit 1; fi
  sed -i 's/^DASHBOARD_SECRET=.*/DASHBOARD_SECRET=fixture/' .env
  bash quick-start.sh render >dashboard
  grep -Fq 'Host(`admin.example.test`)' dashboard
  grep -q 'service: api@internal' dashboard
  grep -q 'basicauth.usersfile: /run/secrets/dashboard_users' dashboard
  grep -q -- '--api.insecure=false' dashboard
  if [[ $mode == http ]]; then
    grep -q 'dashboard-proxy,dashboard-auth' dashboard
  else
    grep -q 'traefik-dashboard.tls.certresolver: le' dashboard
  fi
  printf '%s\n' 'TRAEFIK_IMAGE_VERSION=latest' >>.env
  if bash quick-start.sh render >/dev/null 2>&1; then exit 1; fi
done
printf 'PASS: both topologies, Catapp, production, dashboard, isolation and localization.\n'
