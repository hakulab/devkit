#!/usr/bin/env nu

# ==================================================================================================
# Pin niks3 Store Paths
# ==================================================================================================

const DEFAULT_SERVER_URL = "https://niks3.hakula.xyz"

def fetch-auth-token [script: string]: nothing -> string {
  let token_output = (^sh -c $script | complete)
  if $token_output.exit_code != 0 {
    print -e "Failed to obtain niks3 auth token."
    exit 1
  }

  let parsed = (try { $token_output.stdout | from json })
  let token = if ($parsed | describe | str starts-with "record") {
    $parsed.token? | default ""
  } else {
    ""
  }
  if (($token | describe) != "string") or ($token | is-empty) {
    print -e "Auth token script did not return a valid token."
    exit 1
  }

  $token
}

# Build, push, and pin Nix store paths in niks3.
def main [] {
  let server_url = (
    $env.NIKS3_SERVER_URL?
    | default ""
    | str trim
    | default --empty $DEFAULT_SERVER_URL
  )

  let niks3_bin = (
    $env.NIKS3_BIN?
    | default ""
    | str trim
    | default --empty "niks3"
  )

  let auth_token = ($env.NIKS3_AUTH_TOKEN? | default "" | str trim)

  # Fall back to AUTH_TOKEN_SCRIPT for direct callers using the legacy variable name.
  let auth_token_script = (
    $env.NIKS3_AUTH_TOKEN_SCRIPT?
    | default ""
    | str trim
    | default --empty ($env.AUTH_TOKEN_SCRIPT? | default "" | str trim)
  )

  let has_auth_token = ($auth_token | is-not-empty)
  let has_auth_token_script = ($auth_token_script | is-not-empty)
  if $has_auth_token and $has_auth_token_script {
    print -e "NIKS3_AUTH_TOKEN and NIKS3_AUTH_TOKEN_SCRIPT are mutually exclusive."
    exit 1
  }
  if (not $has_auth_token) and (not $has_auth_token_script) {
    print -e "Either NIKS3_AUTH_TOKEN or NIKS3_AUTH_TOKEN_SCRIPT must be set."
    exit 1
  }

  # Keep NIKS3_AUTH_TOKEN out of child environments so niks3 reads only the temporary token file.
  hide-env -i NIKS3_AUTH_TOKEN

  let pins = (
    $env.PINS
    | from json
    | transpose name installable
  )

  for pin in $pins {
    let paths = (
      ^nix build $pin.installable
        --no-link
        --print-out-paths
        --print-build-logs
      | lines
      | str trim
      | where ($it | is-not-empty)
    )
    if ($paths | length) != 1 {
      print -e $"Expected a single output path for ($pin.installable), got ($paths | length). Select one output such as .#default.out."
      exit 1
    }
    let store_path = $paths.0

    let token = if $has_auth_token {
      $auth_token
    } else {
      fetch-auth-token $auth_token_script
    }
    let token_file = (mktemp -t "niks3-auth-token.XXXXXX")
    try {
      ^chmod 600 $token_file
      $token | save --force $token_file

      (
        ^$niks3_bin push
          --server-url $server_url
          --auth-token-path $token_file
          $store_path
      )
      with-env {NIKS3_AUTH_TOKEN_FILE: $token_file} {
        ^$niks3_bin pins create --server-url $server_url $pin.name $store_path
      }
    } catch {|err|
      rm -f $token_file
      error make $err.raw
    }
    rm -f $token_file
  }
}
