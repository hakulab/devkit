#!/usr/bin/env bash
set -euo pipefail

[[ "${RUNNER_ENVIRONMENT:-}" == 'github-hosted' ]] || exit 0

df -h /
sudo rm -rf \
  /usr/share/dotnet \
  /usr/local/lib/android \
  /usr/local/.ghcup/ghc \
  /opt/ghc \
  /opt/hostedtoolcache/CodeQL
df -h /
