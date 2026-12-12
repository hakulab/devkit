#!/usr/bin/env nu

# ==================================================================================================
# auth-token Stub
# ==================================================================================================

def main [] {
  let log = ($env.NIKS3_PIN_TEST_LOG? | default "")
  if ($log | is-not-empty) {
    $"({cmd: "auth"} | to json --raw)\n" | save --append $log
  }

  let raw_stdout = $env.NIKS3_PIN_AUTH_STDOUT?
  if $raw_stdout != null {
    print $raw_stdout
  }

  let exit_code = ($env.NIKS3_PIN_AUTH_EXIT_CODE? | default "")
  if ($exit_code | is-not-empty) {
    exit ($exit_code | into int)
  }

  if $raw_stdout != null {
    return
  }

  let counter_file = ($env.NIKS3_PIN_AUTH_COUNTER_FILE? | default "")
  if ($counter_file | is-not-empty) {
    let current = if ($counter_file | path exists) {
      open --raw $counter_file | into int
    } else {
      0
    }
    let next = $current + 1
    $"($next)" | save --force $counter_file
    let prefix = ($env.NIKS3_PIN_AUTH_TOKEN_PREFIX? | default "test-oidc-token")
    print ({token: $"($prefix)-($next)"} | to json --raw)
    return
  }

  print ({token: ($env.NIKS3_PIN_AUTH_TOKEN? | default "")} | to json --raw)
}
