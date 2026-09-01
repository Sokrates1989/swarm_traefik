#!/usr/bin/env bash

# Renders both supported stack variants and enforces the production baseline.

set -Eeuo pipefail

REPOSITORY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPOSITORY_ROOT
TEMP_DIR="$(mktemp -d)"
readonly TEMP_DIR
readonly ENV_FILE="${TEMP_DIR}/traefik.env"

# Removes private temporary render inputs on every exit path.
cleanup() {
  rm -rf -- "$TEMP_DIR"
}
trap cleanup EXIT

command -v docker >/dev/null 2>&1 || {
  echo "Error: docker is required to render the stack files." >&2
  exit 1
}
docker compose version >/dev/null 2>&1 || {
  echo "Error: the Docker Compose plugin is required." >&2
  exit 1
}

cat >"$ENV_FILE" <<'EOF'
ROOT_PATH_CONFIG=/tmp/traefik-config-test
TRAEFIK_IMAGE_NAME=traefik
TRAEFIK_IMAGE_VERSION=3.7.12
ACME_EMAIL=operator@example.test
EOF

for stack_file in config-stack.yml config-stack-no-https.yaml; do
  rendered_file="${TEMP_DIR}/${stack_file}.rendered"
  services="$(docker compose --env-file "$ENV_FILE" \
    -f "${REPOSITORY_ROOT}/${stack_file}" config --services)"
  [[ "$services" == "traefik" ]] || {
    echo "Error: ${stack_file} must define only the Traefik service." >&2
    exit 1
  }

  docker compose --env-file "$ENV_FILE" \
    -f "${REPOSITORY_ROOT}/${stack_file}" config >"$rendered_file"
  grep -q 'image: traefik:3.7.12' "$rendered_file"
  grep -q '/var/run/docker.sock:/var/run/docker.sock:ro' \
    "${REPOSITORY_ROOT}/${stack_file}"
  if grep -Eq 'api\.(dashboard|insecure)=true|entrypoints\.bolt|catapp|:latest([[:space:]]|$)' \
    "$rendered_file"; then
    echo "Error: ${stack_file} contains a forbidden demo, API, or mutable image setting." >&2
    exit 1
  fi
done

grep -q 'entrypoints.http.http.redirections.entrypoint.to=https' \
  "${REPOSITORY_ROOT}/config-stack.yml"
grep -q 'entrypoints.https.http.aliasheadersstrategy=reject' \
  "${REPOSITORY_ROOT}/config-stack.yml"
grep -q 'entrypoints.https.http.encodedcharacters.allowencodedslash=false' \
  "${REPOSITORY_ROOT}/config-stack.yml"
grep -q 'certificatesresolvers.le.acme.email=operator@example.test' \
  "${TEMP_DIR}/config-stack.yml.rendered"

echo "PASS: Traefik stack variants satisfy the production baseline."
