#!/usr/bin/env bash
set -euo pipefail

# Verifies the loopback-by-default published port binding (#231):
#   - compose.yml binds host_binding_ipv4 to HARBOR_HOST_BIND_ADDRESS with a
#     0.0.0.0 fallback, so a .env without the key neither breaks `harbor up`
#     (empty IP) nor silently switches an existing install to loopback.
#   - profiles/default.env ships 127.0.0.1 for fresh installs.
#   - a fresh .env gets 127.0.0.1, an existing .env without the key keeps
#     0.0.0.0 when `harbor config update` merges the new default in, and
#     `harbor config set host.bind_address` round-trips.

repo_dir="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# 1. Static contract.
grep -Eq 'com\.docker\.network\.bridge\.host_binding_ipv4: \$\{HARBOR_HOST_BIND_ADDRESS:-0\.0\.0\.0\}' "$repo_dir/compose.yml" \
  || fail "compose.yml must bind host_binding_ipv4 to \${HARBOR_HOST_BIND_ADDRESS:-0.0.0.0}"
grep -qx 'HARBOR_HOST_BIND_ADDRESS="127.0.0.1"' "$repo_dir/profiles/default.env" \
  || fail 'profiles/default.env must set HARBOR_HOST_BIND_ADDRESS="127.0.0.1"'

# Throwaway HARBOR_HOME that reuses the repo's defaults and scripts while
# keeping .env writes inside a temp directory.
home=$(mktemp -d -t harbor-bind.XXXXXX)
home2=$(mktemp -d -t harbor-bind2.XXXXXX)
cleanup() { rm -rf "$home" "$home2"; }
trap cleanup EXIT

link_home() {
  local d="$1"
  ln -s "$repo_dir/harbor.sh" "$d/harbor.sh"
  ln -s "$repo_dir/profiles" "$d/profiles"
  ln -s "$repo_dir/services" "$d/services"
  ln -s "$repo_dir/routines" "$d/routines"
  ln -s "$repo_dir/.scripts" "$d/.scripts"
}

link_home "$home"
link_home "$home2"

run_harbor() {
  local d="$1"
  shift
  HARBOR_HOME="$d" bash "$d/harbor.sh" "$@"
}

get_bind() {
  run_harbor "$1" config get host.bind_address 2>/dev/null | tail -1
}

# 2. Fresh install: .env is created from the default profile -> loopback.
fresh=$(get_bind "$home")
[ "$fresh" = "127.0.0.1" ] || fail "fresh install host.bind_address='$fresh' (expected 127.0.0.1)"

# 3. Existing install: .env without the key keeps the previous LAN binding.
grep -v '^HARBOR_HOST_BIND_ADDRESS=' "$home/.env" > "$home/.env.tmp"
mv "$home/.env.tmp" "$home/.env"

update_out=$(run_harbor "$home" config update 2>&1)
printf '%s\n' "$update_out" | grep -q 'kept the previous LAN port binding' \
  || fail "config update did not print the upgrade notice for an existing install"
kept=$(get_bind "$home")
[ "$kept" = "0.0.0.0" ] || fail "existing install host.bind_address='$kept' (expected 0.0.0.0)"
grep -qx 'HARBOR_HOST_BIND_ADDRESS="0.0.0.0"' "$home/.env" \
  || fail "existing .env did not pin HARBOR_HOST_BIND_ADDRESS=0.0.0.0 after merge"

# 4. Second merge is quiet and keeps the value.
update_out2=$(run_harbor "$home" config update 2>&1)
if printf '%s\n' "$update_out2" | grep -q 'kept the previous LAN port binding'; then
  fail "config update repeated the upgrade notice when the key is already set"
fi
[ "$(get_bind "$home")" = "0.0.0.0" ] \
  || fail "existing install binding changed on a second config update"

# 5. Explicit opt-in round-trips through harbor config set.
run_harbor "$home" config set host.bind_address 127.0.0.1 >/dev/null 2>&1
[ "$(get_bind "$home")" = "127.0.0.1" ] \
  || fail "config set host.bind_address 127.0.0.1 did not persist"

# 6. A fresh install that runs `config update` keeps 127.0.0.1.
[ "$(get_bind "$home2")" = "127.0.0.1" ] || fail "second fresh install is not loopback"
run_harbor "$home2" config update >/dev/null 2>&1
[ "$(get_bind "$home2")" = "127.0.0.1" ] \
  || fail "fresh install lost its loopback default after config update"

echo 'Network bind address contract passed'
