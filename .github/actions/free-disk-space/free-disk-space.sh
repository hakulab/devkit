#!/usr/bin/env bash
set -euo pipefail

[[ "${RUNNER_ENVIRONMENT:-}" == "github-hosted" ]] || exit 0

df -h /

shopt -s nullglob
paths=(
  /opt/az
  /opt/ghc
  /opt/hostedtoolcache/CodeQL
  /usr/lib/jvm
  /usr/local/.ghcup/ghc
  /usr/local/graalvm
  /usr/local/julia*
  /usr/local/lib/android
  /usr/local/share/boost
  /usr/share/dotnet
  /usr/share/swift
)

pids=()
for path in "${paths[@]}"; do
  [[ -e "$path" ]] || continue
  sudo rm -rf "$path" &
  pids+=("$!")
done

rc=0
for pid in "${pids[@]}"; do
  wait "$pid" || rc="$?"
done

df -h /
exit "$rc"
