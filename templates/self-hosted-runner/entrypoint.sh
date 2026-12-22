#!/usr/bin/env bash
# Register or restore a GitHub Actions runner using /runner-data, then run it without RUNNER_TOKEN.

set -euo pipefail

cd /home/runner

config_files=(
  .credentials
  .credentials_rsaparams
  .runner
)

if [[ -f /runner-data/.runner ]]; then
  for file in "${config_files[@]}"; do
    cp -a "/runner-data/$file" "/home/runner/$file"
  done
else
  : "${REPO_URL:?REPO_URL must be set for initial runner registration}"
  : "${RUNNER_NAME:?RUNNER_NAME must be set for initial runner registration}"
  : "${RUNNER_LABELS:?RUNNER_LABELS must be set for initial runner registration}"
  : "${RUNNER_TOKEN:?RUNNER_TOKEN must be set for initial runner registration}"

  ./config.sh \
    --unattended \
    --replace \
    --url "$REPO_URL" \
    --token "$RUNNER_TOKEN" \
    --name "$RUNNER_NAME" \
    --labels "$RUNNER_LABELS" \
    --work /tmp/runner/work

  cp -a "${config_files[@]}" /runner-data/
fi

unset RUNNER_TOKEN
exec ./run.sh
