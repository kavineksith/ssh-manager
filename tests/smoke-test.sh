#!/usr/bin/env bash
# Smoke test: runs core commands in a temp directory.
set -euo pipefail
export SSHM_HOME="$(mktemp -d)"
S="$(dirname "$0")/../ssh-manager.sh"
"$S" token -l 32 | grep -Eq '^[A-Za-z0-9]{32}$'
"$S" keygen -n t1 >/dev/null 2>&1
"$S" validate "$SSHM_HOME/keys/t1.pub" >/dev/null 2>&1
"$S" env add -k T -l 16 >/dev/null 2>&1
echo "smoke test passed"
