#!/usr/bin/env nu

# ==================================================================================================
# gh Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let entry = {
    tool: "gh"
    args: $args
    has_gh_token: ($env.GH_TOKEN? | is-not-empty)
  }
  $"($entry | to json --raw)\n" | save --append $env.NIX_UPDATE_TEST_LOG

  if ($args | length) != 2 or $args.0 != "api" {
    print -e $"unexpected gh arguments: ($args | str join ' ')"
    exit 1
  }

  let endpoint = $args.1
  let responses = ($env.NIX_UPDATE_TEST_GH_RESPONSES? | default "{}" | from json)
  let response = ($responses | get -o $endpoint)
  if $response == null {
    print -e $"unexpected gh api endpoint: ($endpoint)"
    exit 1
  }

  print ($response | to json --raw)
}
