#!/usr/bin/env bash
# Register and start a Docker-based self-hosted GitHub Actions runner backed by a shared nix-daemon.
# Requires docker compose and an authenticated gh CLI with repository admin access.

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bootstrap.sh <owner/repo> [runner-name] [runner-labels]

Mint a transient GitHub Actions registration token, start the nix-daemon and
runner services, fix cargo-cache volume ownership, and recreate the runner
without RUNNER_TOKEN so no registration token persists.

If the runner-data volume already contains .runner, existing registration is
reused. To re-register cleanly without clearing nix-store or cargo-cache, stop
the runner and remove the runner-data volume before rerunning this script.

Environment variables:
  RUNNER_PLATFORM  Target container platform (default: linux/amd64)
EOF
}

cleanup_runner() {
  unset token || true
  RUNNER_TOKEN="" docker compose rm \
    -f \
    -s \
    runner \
    >/dev/null 2>&1 || true
}

wait_for_registration() {
  local elapsed=0
  local timeout=60

  while ((elapsed < timeout)); do
    if docker compose exec -T runner test -f /runner-data/.runner \
      && docker compose exec -T runner test -f /runner-data/.credentials; then
      return 0
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done

  echo "Timed out waiting for runner registration in /runner-data" >&2
  return 1
}

main() {
  local args=()

  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      -h | --help)
        usage
        return 0
        ;;
      -*)
        echo "Unknown option: $1" >&2
        usage >&2
        return 2
        ;;
      *)
        args+=("$1")
        shift
        ;;
    esac
  done

  if [[ "${#args[@]}" -lt 1 || "${#args[@]}" -gt 3 ]]; then
    usage >&2
    return 2
  fi

  local repo="${args[0]}"
  if [[ ! "$repo" =~ ^[^/]+/[^/]+$ ]]; then
    echo "Repository must be in OWNER/REPO format: $repo" >&2
    return 2
  fi

  local repo_name="${repo#*/}"
  local runner_name="${args[1]:-${repo_name}-runner}"
  local runner_labels="${args[2]:-self-hosted-linux}"
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  cd "$script_dir"

  export REPO_URL="https://github.com/$repo"
  export RUNNER_NAME="$runner_name"
  export RUNNER_LABELS="$runner_labels"

  token="$(
    gh api "repos/$repo/actions/runners/registration-token" \
      -X POST \
      --jq .token
  )"

  trap cleanup_runner EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  RUNNER_TOKEN="$token" docker compose up -d nix-daemon runner
  unset token

  wait_for_registration

  # Named Docker volumes default to root ownership; match the runner user.
  docker compose exec \
    -T \
    -u 0 \
    runner \
    chown -R runner:runner /home/runner/.cargo

  RUNNER_TOKEN="" docker compose up \
    -d \
    --force-recreate \
    --no-deps \
    runner

  trap - EXIT INT TERM
}

main "$@"
