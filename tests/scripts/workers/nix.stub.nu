#!/usr/bin/env nu

# ==================================================================================================
# nix Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let separator = (
    $args
    | enumerate
    | where item == "-c"
    | get -o 0.index
  )
  if ($args | get -o 0) != "develop" or $separator == null or ($args | length) <= ($separator + 1) {
    print -e $"unexpected nix arguments: ($args | str join ' ')"
    exit 1
  }

  let nix_args = ($args | first $separator)
  let cmd = ($args | get ($separator + 1))
  let rest = ($args | skip ($separator + 2))
  let entry = {
    tool: "nix"
    args: $nix_args
    command: ($cmd | path basename)
    has_gh_token: ($env.GH_TOKEN? | is-not-empty)
    has_steps_env: ($env.WORKER_PNPM_STEPS? | is-not-empty)
  }
  $"($entry | to json --raw)\n" | save --append $env.WORKERS_TEST_LOG

  ^$cmd ...$rest
}
