#!/usr/bin/env nu

# ==================================================================================================
# nix Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let entry = {
    tool: "nix"
    args: $args
    has_gh_token: ($env.GH_TOKEN? | is-not-empty)
  }
  $"($entry | to json --raw)\n" | save --append $env.NIX_UPDATE_TEST_LOG

  let files = ($env.NIX_UPDATE_TEST_NIX_FILES? | default "{}" | from json)
  for item in ($files | transpose path content) {
    $item.content | save --force $item.path
  }
}
