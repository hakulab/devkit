#!/usr/bin/env nu

# ==================================================================================================
# Self-Hosted Runner Bootstrap
# ==================================================================================================

const SCRIPT_DIR = path self "."
const REGISTRATION_TIMEOUT = 60

# Register and start a Docker self-hosted GitHub Actions runner backed by a shared nix-daemon.
def main [
  repo: string # Target repository as OWNER/REPO
  runner_name?: string # Runner name (default: <repo>-runner)
  runner_labels?: string # Comma-separated runner labels (default: self-hosted-linux)
  --re-register # Clear existing registration files in runner-data before registering
] {
  if ($repo !~ '^[^/]+/[^/]+$') {
    error make {msg: $"Repository must be in OWNER/REPO format: ($repo)"}
  }

  let repo_name = ($repo | split row "/" | get 1)
  let resolved_name = ($runner_name | default $"($repo_name)-runner")
  let resolved_labels = ($runner_labels | default "self-hosted-linux")

  cd $SCRIPT_DIR

  with-env {
    REPO_URL: $"https://github.com/($repo)"
    RUNNER_NAME: $resolved_name
    RUNNER_LABELS: $resolved_labels
  } {
    if $re_register {
      clear-registration
    }

    if (is-registered) {
      with-env {RUNNER_TOKEN: ""} {
        (
          ^docker compose up
            -d
            --build
            nix-daemon
            runner
        )
      }
      return
    }

    let token = (mint-registration-token $repo)
    try {
      with-env {RUNNER_TOKEN: $token} {
        (
          ^docker compose up
            -d
            --build
            nix-daemon
            runner
        )
      }
      wait-for-registration
      recreate-runner-without-token
    } catch {|err|
      cleanup-runner
      error make $err.raw
    }
  }
}

def clear-registration []: nothing -> nothing {
  cleanup-runner
  with-env {RUNNER_TOKEN: ""} {
    (
      ^docker compose run
        --rm
        --no-deps
        --entrypoint rm
        runner
        -f
        "/runner-data/.runner"
        "/runner-data/.credentials"
        "/runner-data/.credentials_rsaparams"
    )
  }
}

def is-registered []: nothing -> bool {
  with-env {RUNNER_TOKEN: ""} {
    let result = (
      ^docker compose run
        --rm
        --no-deps
        --entrypoint test
        runner
        -f
        "/runner-data/.runner"
      | complete
    )
    $result.exit_code == 0
  }
}

def mint-registration-token [repo: string]: nothing -> string {
  let token = (
    ^gh api $"repos/($repo)/actions/runners/registration-token"
      --method POST
      --jq ".token"
    | str trim
  )
  if ($token | is-empty) {
    error make {msg: $"GitHub API returned an empty registration token for ($repo)"}
  }

  $token
}

def wait-for-registration [] {
  for _ in 0..<$REGISTRATION_TIMEOUT {
    let runner_file = (^docker compose exec -T runner test -f "/runner-data/.runner" | complete)
    let credentials_file = (
      ^docker compose exec -T runner test -f "/runner-data/.credentials"
      | complete
    )
    if $runner_file.exit_code == 0 and $credentials_file.exit_code == 0 {
      return
    }
    sleep 1sec
  }

  error make {msg: "Timed out waiting for runner registration in /runner-data"}
}

def recreate-runner-without-token []: nothing -> nothing {
  with-env {RUNNER_TOKEN: ""} {
    (
      ^docker compose up
        -d
        --force-recreate
        --no-deps
        runner
    )
  }
}

def cleanup-runner []: nothing -> nothing {
  with-env {RUNNER_TOKEN: ""} {
    (
      ^docker compose rm
        --stop
        --force
        runner
      | complete
      | ignore
    )
  }
}
