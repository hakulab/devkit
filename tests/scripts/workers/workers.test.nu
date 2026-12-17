# ==================================================================================================
# Workers Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../../scripts/workers.nu"
const REPO = "example/site"
const SHA = "0123456789abcdef0123456789abcdef01234567"
const OTHER_SHA = "fedcba9876543210fedcba9876543210fedcba98"

# --------------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------------

def pr-event [
  --action: string = "synchronize"
  --number: int = 42
  --sha: string = $SHA
  --head-repo: string = $REPO
  --login: string = "contributor"
] {
  {
    action: $action
    number: $number
    pull_request: {
      head: {
        sha: $sha
        repo: {
          full_name: $head_repo
        }
      }
      user: {
        login: $login
      }
    }
  }
}

def run-workers [
  --case-dir: string = ""
  --event-name: string = "push"
  --ref: string = "refs/heads/main"
  --sha: string = $SHA
  --git-head: string = $SHA
  --event: any = null
  --directory: string = "."
  --dev-shell: string = ""
  --install
  --wrangler-environment: string = ""
  --d1-database: string = ""
  --cloudflare-api-token: string = "cf_test_token"
  --gh-responses: record = {}
  --pnpm-responses: record = {}
] {
  let root = if $case_dir != "" {
    $env.TMPDIR | path join $case_dir
  } else {
    $env.TMPDIR
  }
  mkdir $root

  let log = ($root | path join "calls.jsonl")
  let github_output = ($root | path join "github-output")
  "" | save --force $github_output

  let runner_temp = ($root | path join "runner-temp")
  mkdir $runner_temp

  let event_path = ($root | path join "event.json")
  if $event != null {
    $event | to json | save --force $event_path
  }

  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)
  hide-env -i WORKER_PNPM_STEPS WRANGLER_OUTPUT_FILE_PATH

  let result = (
    with-env {
      PATH: $path
      WORKERS_TEST_LOG: $log
      WORKERS_TEST_GIT_HEAD: $git_head
      WORKERS_TEST_GH_RESPONSES: ($gh_responses | to json --raw)
      WORKERS_TEST_PNPM_RESPONSES: ($pnpm_responses | to json --raw)
      GH_TOKEN: "ghs_test_token"
      CLOUDFLARE_API_TOKEN: $cloudflare_api_token
      WORKER_DIRECTORY: $directory
      WORKER_DEV_SHELL: $dev_shell
      WORKER_INSTALL: (if $install { "true" } else { "false" })
      WRANGLER_ENVIRONMENT: $wrangler_environment
      D1_DATABASE: $d1_database
      GITHUB_EVENT_NAME: $event_name
      GITHUB_EVENT_PATH: $event_path
      GITHUB_OUTPUT: $github_output
      GITHUB_REF: $ref
      GITHUB_REPOSITORY: $REPO
      GITHUB_SHA: $sha
      RUNNER_TEMP: $runner_temp
    } {
      if ($SCRIPT | path exists) {
        run-script $SCRIPT
      } else {
        ^workers | complete
      }
    }
  )

  let calls = if ($log | path exists) {
    open --raw $log | from json --objects
  } else {
    []
  }
  let outputs = (open --raw $github_output | lines)
  assert (ls $runner_temp | is-empty) "expected temporary wrangler output files to be cleaned up"

  {
    result: $result
    calls: $calls
    outputs: $outputs
  }
}

# --------------------------------------------------------------------------------------------------
# Branch deploy
# --------------------------------------------------------------------------------------------------

def "test deploys branch directly without install" [] {
  let gh = {"repos/example/site/git/ref/heads/main": {object: {sha: $SHA}}}

  let out = (
    run-workers
      --directory "site"
      --wrangler-environment "production"
      --gh-responses $gh
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert equal $out.result.stderr ""
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/git/ref/heads/main"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["develop" "--print-build-logs"]
      command: "pnpm"
      has_gh_token: false
      has_steps_env: false
    }
    {
      tool: "pnpm"
      args: ["--dir" "site" "run" "deploy" "--env=production"]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
  ]
  assert equal $out.outputs ["applied=true"]
}

def "test deploys branch with install, migrations, and dev shell" [] {
  let gh = {"repos/example/site/git/ref/heads/main": {object: {sha: $SHA}}}

  let out = (
    run-workers
      --directory "apps/worker"
      --dev-shell "web"
      --install
      --d1-database "app-db"
      --gh-responses $gh
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert equal $out.result.stderr ""
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/git/ref/heads/main"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["develop" ".#web" "--print-build-logs"]
      command: "nu"
      has_gh_token: false
      has_steps_env: true
    }
    {
      tool: "pnpm"
      args: ["--dir" "apps/worker" "install" "--frozen-lockfile"]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
    {
      tool: "pnpm"
      args: [
        "--dir"
        "apps/worker"
        "exec"
        "wrangler"
        "d1"
        "migrations"
        "apply"
        "app-db"
        "--remote"
        # Nushell's script CLI splices an empty `--flag=` value as `--flag=""`.
        '--env=""'
      ]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
    {
      tool: "pnpm"
      args: ["--dir" "apps/worker" "run" "deploy" '--env=""']
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
  ]
  assert equal $out.outputs ["applied=true"]
}

def "test skips branch deploy when head moved" [] {
  let gh = {"repos/example/site/git/ref/heads/main": {object: {sha: $OTHER_SHA}}}

  let out = (
    run-workers
      --install
      --gh-responses $gh
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  let notice = $"::notice::Skipping deploy because the branch moved on to ($OTHER_SHA)"
  assert str contains $out.result.stdout $notice
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/git/ref/heads/main"]
      has_gh_token: true
    }
  ]
  assert equal $out.outputs []
}

# --------------------------------------------------------------------------------------------------
# Pull request preview
# --------------------------------------------------------------------------------------------------

def "test deploys pull request preview with install" [] {
  let event = (pr-event)
  let gh = {
    "repos/example/site/pulls/42": {
      state: "open"
      head: {sha: $SHA}
    }
  }
  let pnpm = {
    exec: {
      wrangler_output: [
        {
          type: "preview"
          preview_urls: ["https://pr-42.example.workers.dev"]
          deployment_urls: ["https://abc1234.example.workers.dev"]
        }
      ]
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --directory "docs"
      --install
      --gh-responses $gh
      --pnpm-responses $pnpm
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert equal $out.result.stderr ""
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/pulls/42"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["develop" "--print-build-logs"]
      command: "nu"
      has_gh_token: false
      has_steps_env: true
    }
    {
      tool: "pnpm"
      args: ["--dir" "docs" "install" "--frozen-lockfile"]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
    {
      tool: "pnpm"
      args: [
        "--dir"
        "docs"
        "exec"
        "wrangler"
        "preview"
        "--name"
        "pr-42"
        "--message"
        $"PR #42 @ ($SHA)"
      ]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
  ]
  let deploy_times = (
    $out.outputs
    | where {|line| $line | str starts-with "deploy-time="}
    | str replace "deploy-time=" ""
  )
  assert equal ($deploy_times | length) 1
  let deploy_time = $deploy_times.0
  let timestamp_pattern = '^\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC$'
  assert ($deploy_time =~ $timestamp_pattern) $"unexpected deploy-time: ($deploy_time)"
  assert equal $out.outputs [
    "preview-url=https://pr-42.example.workers.dev"
    "deployment-url=https://abc1234.example.workers.dev"
    "short-sha=0123456"
    $"deploy-time=($deploy_time)"
    "applied=true"
  ]
}

def "test rejects invalid preview URL from wrangler" [] {
  let event = (pr-event)
  let gh = {
    "repos/example/site/pulls/42": {
      state: "open"
      head: {sha: $SHA}
    }
  }
  let pnpm = {
    exec: {
      wrangler_output: [
        {
          type: "preview"
          preview_urls: ["http://pr-42.example.workers.dev"]
          deployment_urls: ["https://abc1234.example.workers.dev"]
        }
      ]
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --gh-responses $gh
      --pnpm-responses $pnpm
  )

  assert ($out.result.exit_code != 0) "expected invalid preview URL to fail"
  assert str contains $out.result.stderr "Wrangler returned an invalid preview or deployment URL"
  assert equal $out.outputs []
}

def "test cleans up temp file when wrangler preview fails" [] {
  let event = (pr-event)
  let gh = {
    "repos/example/site/pulls/42": {
      state: "open"
      head: {sha: $SHA}
    }
  }
  let pnpm = {
    exec: {
      stderr: "Wrangler preview failed\n"
      exit_code: 5
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --gh-responses $gh
      --pnpm-responses $pnpm
  )

  assert ($out.result.exit_code != 0) "expected failed wrangler preview to fail"
  assert str contains $out.result.stderr "Wrangler preview failed"
  assert equal $out.outputs []
}

def "test skips ineligible or stale pull request previews" [] {
  let git_call = {
    tool: "git"
    args: ["rev-parse" "HEAD"]
  }
  let gh_call = {
    tool: "gh"
    args: ["api" "repos/example/site/pulls/42"]
    has_gh_token: true
  }
  let cases = [
    {
      name: "fork-pr"
      event: (pr-event --head-repo "other/site")
      gh: {}
      expected_calls: [$git_call]
    }
    {
      name: "dependabot-pr"
      event: (pr-event --login "dependabot[bot]")
      gh: {}
      expected_calls: [$git_call]
    }
    {
      name: "stale-sha"
      event: (pr-event)
      gh: {
        "repos/example/site/pulls/42": {
          state: "open"
          head: {sha: $OTHER_SHA}
        }
      }
      expected_calls: [$git_call $gh_call]
    }
    {
      name: "closed-pr"
      event: (pr-event)
      gh: {
        "repos/example/site/pulls/42": {
          state: "closed"
          head: {sha: $SHA}
        }
      }
      expected_calls: [$git_call $gh_call]
    }
  ]

  for case in $cases {
    let out = (
      run-workers
        --case-dir $case.name
        --event-name "pull_request"
        --event $case.event
        --install
        --gh-responses $case.gh
    )

    assert equal $out.result.exit_code 0 $"($case.name): ($out.result.stderr)"
    assert equal $out.calls $case.expected_calls $case.name
    assert equal $out.outputs [] $case.name
  }
}

# --------------------------------------------------------------------------------------------------
# Pull request preview cleanup
# --------------------------------------------------------------------------------------------------

def "test deletes pull request preview with install" [] {
  let event = (pr-event --action "closed")
  let gh = {"repos/example/site/pulls/42": {state: "closed"}}

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --install
      --gh-responses $gh
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert equal $out.result.stderr ""
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/pulls/42"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["develop" "--print-build-logs"]
      command: "nu"
      has_gh_token: false
      has_steps_env: true
    }
    {
      tool: "pnpm"
      args: ["--dir" "." "install" "--frozen-lockfile"]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
    {
      tool: "pnpm"
      args: [
        "--dir"
        "."
        "exec"
        "wrangler"
        "preview"
        "delete"
        "--name"
        "pr-42"
        "--skip-confirmation"
      ]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
  ]
  assert equal $out.outputs ["applied=true"]
}

def "test treats wrangler 10025 cleanup error as applied" [] {
  let event = (pr-event --action "closed")
  let gh = {"repos/example/site/pulls/42": {state: "closed"}}
  let pnpm = {
    exec: {
      wrangler_output: [
        {
          type: "command-failed"
          code: 10025
        }
      ]
      stderr: "Preview does not exist\n"
      exit_code: 1
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --gh-responses $gh
      --pnpm-responses $pnpm
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert str contains $out.result.stderr "Preview does not exist"
  assert equal $out.outputs ["applied=true"]
}

def "test fails cleanup on non-10025 wrangler error" [] {
  let event = (pr-event --action "closed")
  let gh = {"repos/example/site/pulls/42": {state: "closed"}}
  let pnpm = {
    exec: {
      wrangler_output: [
        {
          type: "command-failed"
          code: 10000
        }
      ]
      stderr: "Authentication error\n"
      exit_code: 7
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --gh-responses $gh
      --pnpm-responses $pnpm
  )

  assert equal $out.result.exit_code 7
  assert str contains $out.result.stderr "Authentication error"
  assert equal $out.outputs []
}

def "test fails cleanup when pnpm install fails" [] {
  let event = (pr-event --action "closed")
  let gh = {"repos/example/site/pulls/42": {state: "closed"}}
  let pnpm = {
    install: {
      stderr: "ERR_PNPM_OUTDATED_LOCKFILE\n"
      exit_code: 3
    }
  }

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --install
      --gh-responses $gh
      --pnpm-responses $pnpm
  )

  assert equal $out.result.exit_code 3
  assert str contains $out.result.stderr "ERR_PNPM_OUTDATED_LOCKFILE"
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/pulls/42"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["develop" "--print-build-logs"]
      command: "nu"
      has_gh_token: false
      has_steps_env: true
    }
    {
      tool: "pnpm"
      args: ["--dir" "." "install" "--frozen-lockfile"]
      has_gh_token: false
      has_steps_env: false
      has_cf_token: true
    }
  ]
  assert equal $out.outputs []
}

def "test skips cleanup when pull request reopened" [] {
  let event = (pr-event --action "closed")
  let gh = {"repos/example/site/pulls/42": {state: "open"}}

  let out = (
    run-workers
      --event-name "pull_request"
      --event $event
      --install
      --gh-responses $gh
  )
  assert equal $out.result.exit_code 0 $out.result.stderr

  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/pulls/42"]
      has_gh_token: true
    }
  ]
  assert equal $out.outputs []
}

# --------------------------------------------------------------------------------------------------
# Guards
# --------------------------------------------------------------------------------------------------

def "test fails without Cloudflare API token before nix develop" [] {
  let gh = {"repos/example/site/git/ref/heads/main": {object: {sha: $SHA}}}

  let out = (
    run-workers
      --cloudflare-api-token ""
      --gh-responses $gh
  )

  assert ($out.result.exit_code != 0) "expected missing Cloudflare token to fail"
  assert str contains $out.result.stderr "Set CLOUDFLARE_API_TOKEN on the Workers step"
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
    {
      tool: "gh"
      args: ["api" "repos/example/site/git/ref/heads/main"]
      has_gh_token: true
    }
  ]
  assert equal $out.outputs []
}

def "test fails when checked-out HEAD mismatches event SHA" [] {
  let out = (run-workers --git-head $OTHER_SHA)

  assert ($out.result.exit_code != 0) "expected HEAD mismatch to fail"
  let message = "Check out the event commit before running the Workers action"
  assert str contains $out.result.stderr $message
  assert equal $out.calls [
    {
      tool: "git"
      args: ["rev-parse" "HEAD"]
    }
  ]
  assert equal $out.outputs []
}
