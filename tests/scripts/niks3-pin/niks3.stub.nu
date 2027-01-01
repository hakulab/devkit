#!/usr/bin/env nu

# ==================================================================================================
# niks3 Stub
# ==================================================================================================

def inspect-token-file [path: string] {
  if ($path | is-empty) or (not ($path | path exists)) {
    return {
      exists: false
      mode: ""
      content: ""
    }
  }

  {
    exists: true
    mode: (ls --long $path | first | get mode)
    content: (open --raw $path)
  }
}

def --wrapped main [...args: string] {
  let flag_index = (
    $args
    | enumerate
    | where item == "--auth-token-path"
    | get -o 0.index
  )
  let flag_token_file = if $flag_index != null {
    $args | get -o ($flag_index + 1) | default ""
  } else {
    ""
  }
  let env_token_file = ($env.NIKS3_AUTH_TOKEN_FILE? | default "")
  let inspected_path = if ($flag_token_file | is-not-empty) {
    $flag_token_file
  } else {
    $env_token_file
  }
  let token_info = (inspect-token-file $inspected_path)

  let entry = {
    cmd: ($env.NIKS3_STUB_NAME? | default "niks3")
    args: $args
    flag_token_file: $flag_token_file
    env_token_file: $env_token_file
    has_auth_token_env: ("NIKS3_AUTH_TOKEN" in $env)
    token_exists: $token_info.exists
    token_mode: $token_info.mode
    token_content: $token_info.content
  }
  $"($entry | to json --raw)\n" | save --append $env.NIKS3_PIN_TEST_LOG

  let is_push = (($args | get -o 0 | default "") == "push")
  let fail_push = (($env.NIKS3_PIN_FAIL_PUSH? | default "") == "1")
  if $is_push and $fail_push {
    print -e "stub niks3 push failed"
    exit 1
  }
}
