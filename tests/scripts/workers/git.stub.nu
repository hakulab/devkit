#!/usr/bin/env nu

# ==================================================================================================
# git Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let entry = {
    tool: "git"
    args: $args
  }
  $"($entry | to json --raw)\n" | save --append $env.WORKERS_TEST_LOG

  if $args == ["rev-parse" "HEAD"] {
    print $env.WORKERS_TEST_GIT_HEAD
  } else {
    print -e $"unexpected git arguments: ($args | str join ' ')"
    exit 1
  }
}
