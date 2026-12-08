#!/bin/bash
#
# Load the checkout's plain text message catalog with English fallback.
declare -A messages=()
locale=en
[[ ${TRAEFIK_LANG:-${LANG:-}} == de* ]] && locale=de
while IFS='=' read -r key value; do
  [[ -z $key ]] || messages[$key]=$value
done <"setup/i18n/$locale.txt"

# Format one trusted catalog message with the caller's data arguments.
msg() {
  local key=$1
  shift
  # shellcheck disable=SC2059
  printf "${messages[$key]:?}\n" "$@"
}

# End the current action on an invalid input or failed safety check.
fail() {
  msg "$@" >&2
  exit 1
}

# Write prompts to stderr so command substitutions receive only the answer.
ask() {
  local reply
  msg "$@" >&2
  IFS= read -r reply || return 1
  printf '%s' "$reply"
}

# Require a positive answer for any deployment or removal.
confirm() {
  local reply
  reply="$(ask "$@")" || return 1
  [[ $reply =~ ^([Yy]|[Yy][Ee][Ss]|[Jj]|[Jj][Aa])$ ]]
}
