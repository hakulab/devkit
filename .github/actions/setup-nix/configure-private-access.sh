#!/usr/bin/env bash
# Append a GitHub access token for private flake inputs to `NIX_CONFIG` in `GITHUB_ENV`.
# Compatible with macOS Bash 3.2 and GNU Bash.

set -euo pipefail

# Set `access-tokens` in `NIX_CONFIG` so it overrides `install-nix-action`'s default
# `github.token` and still applies on preinstalled self-hosted runners where `install-nix-action`
# skips `extra_nix_config`.
delimiter="NIX_CONFIG_EOF_$(
  od \
    -A n \
    -N 16 \
    -t x1 \
    </dev/urandom \
    | tr -d ' \n'
)"

{
  printf 'NIX_CONFIG<<%s\n' "$delimiter"
  if [[ -n "${NIX_CONFIG:-}" ]]; then
    printf '%s\n' "$NIX_CONFIG"
  fi
  printf 'access-tokens = github.com=%s\n' "$PRIVATE_FLAKE_TOKEN"
  printf '%s\n' "$delimiter"
} >>"$GITHUB_ENV"
