#!/usr/bin/env nu

# ==================================================================================================
# nix Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let existing = (^git config --get test.existing | complete)
  {
    args: ($args | str join " ")
    cargo_cli: ($env.CARGO_NET_GIT_FETCH_WITH_CLI? | default "")
    existing: (if $existing.exit_code == 0 { $existing.stdout | str trim } else { "" })
  }
  | to json
  | save --force $env.STUB_META_FILE

  $env.STUB_PROBE_URLS
  | lines
  | where { $in | is-not-empty }
  | each {|url|
    let header = (^git config --get-urlmatch http.extraHeader $url | complete)
    {
      url: $url
      header: (if $header.exit_code == 0 { $header.stdout | str trim } else { "" })
    }
  }
  | to json
  | save --force $env.STUB_OUT_FILE
}
