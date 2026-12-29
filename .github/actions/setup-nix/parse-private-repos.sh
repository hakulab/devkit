#!/usr/bin/env bash
# Validate and normalize `private-repos` into GitHub App token outputs for `setup-nix`.
# Compatible with macOS Bash 3.2 and GNU Bash.

set -euo pipefail

export LC_ALL=C

if [[ "${APP_ID:-}" != *[![:space:]]* || "${APP_PRIVATE_KEY:-}" != *[![:space:]]* ]]; then
  echo "::error::private-repos requires app-id and app-private-key" \
    "(CI_APP_ID and CI_APP_PRIVATE_KEY secrets)"
  exit 1
fi

# GitHub `<owner>/<repo>`: owner is alphanumeric with internal hyphens, and repo allows `._-`.
repo_pattern='^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$'

owner=""
repositories=""

while IFS= read -r entry; do
  [[ -n "$entry" ]] || continue

  entry_owner="${entry%%/*}"
  entry_repo="${entry#*/}"

  if [[ ! "$entry" =~ $repo_pattern || "$entry_repo" == "." || "$entry_repo" == ".." ]]; then
    echo "::error::Invalid private-repos entry '$entry': expected '<owner>/<repo>'"
    exit 1
  fi

  if [[ -z "$owner" ]]; then
    owner="$entry_owner"
  elif [[ "$entry_owner" != "$owner" ]]; then
    echo "::error::private-repos entries must share one owner: got '$owner' and '$entry_owner'"
    exit 1
  fi

  if [[ ",$repositories," != *",$entry_repo,"* ]]; then
    repositories="${repositories:+$repositories,}$entry_repo"
  fi
done < <(printf '%s\n' "${PRIVATE_REPOS:-}" | tr ',\r\n\t ' '\n')

if [[ -z "$owner" ]]; then
  echo "::error::private-repos must list at least one '<owner>/<repo>' entry"
  exit 1
fi

{
  printf 'owner=%s\n' "$owner"
  printf 'repositories=%s\n' "$repositories"
} >>"$GITHUB_OUTPUT"
