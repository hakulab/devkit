#!/usr/bin/env nu

# ==================================================================================================
# nix-update Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let entry = {
    tool: "nix-update"
    args: $args
    has_gh_token: ($env.GH_TOKEN? | is-not-empty)
  }
  $"($entry | to json --raw)\n" | save --append $env.NIX_UPDATE_TEST_LOG

  let actions = ($env.NIX_UPDATE_TEST_ACTIONS? | default "{}" | from json)
  let pkg = ($args | last)
  let action = ($actions | get -o $pkg)
  if $action == null {
    return
  }

  let files = ($action | get -o files | default {})
  for item in ($files | transpose path content) {
    $item.content | save --force $item.path
  }
}
