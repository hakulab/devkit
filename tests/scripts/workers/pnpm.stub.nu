#!/usr/bin/env nu

# ==================================================================================================
# pnpm Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let entry = {
    tool: "pnpm"
    args: $args
    has_gh_token: ($env.GH_TOKEN? | is-not-empty)
    has_steps_env: ($env.WORKER_PNPM_STEPS? | is-not-empty)
    has_cf_token: ($env.CLOUDFLARE_API_TOKEN? | is-not-empty)
  }
  $"($entry | to json --raw)\n" | save --append $env.WORKERS_TEST_LOG

  let subcommand = ($args | get -o 2 | default "")
  let responses = ($env.WORKERS_TEST_PNPM_RESPONSES? | default "{}" | from json)
  let response = ($responses | get -o $subcommand | default {})

  if $response.wrangler_output? != null {
    $response.wrangler_output
    | each {|record| $"($record | to json --raw)\n" }
    | str join
    | save --append $env.WRANGLER_OUTPUT_FILE_PATH
  }

  if $response.stdout? != null {
    print --no-newline $response.stdout
  }

  if $response.stderr? != null {
    print --stderr --no-newline $response.stderr
  }

  let code = ($response.exit_code? | default 0)
  if $code != 0 {
    exit $code
  }
}
