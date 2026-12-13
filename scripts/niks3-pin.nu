#!/usr/bin/env nu

# ==================================================================================================
# Pin niks3 Store Paths
# ==================================================================================================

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
  let raw_niks3_bin = ($env.NIKS3_BIN? | default "")
  let niks3_bin = if ($raw_niks3_bin | is-not-empty) { $raw_niks3_bin } else { "niks3" }

  let raw_server_url = ($env.SERVER_URL? | default "")
  let server_url = if ($raw_server_url | is-not-empty) {
    $raw_server_url
  } else {
    "https://niks3.hakula.xyz"
  }

  let auth_token_script = ($env.AUTH_TOKEN_SCRIPT? | default "")
  if ($auth_token_script | is-empty) {
    print -e "AUTH_TOKEN_SCRIPT must be set."
    exit 1
  }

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
      print -e (
        $"Expected a single output path for ($pin.installable), got ($paths | length). "
        + "Select one output such as .#default.out."
      )
      exit 1
    }
    let store_path = $paths.0

    let token = (fetch-auth-token $auth_token_script)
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
      rm --force $token_file
      error make $err.raw
    }
    rm --force $token_file
  }
}
