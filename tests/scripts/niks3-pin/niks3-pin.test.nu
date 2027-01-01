# ==================================================================================================
# niks3-pin Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../../scripts/niks3-pin.nu"
const DEFAULT_SERVER_URL = "https://niks3.hakula.xyz"

# --------------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------------

def auth-stub [] {
  $env.NU_TEST_STUBS | path join "auth-token"
}

def remaining-token-files [] {
  glob ($env.TMPDIR | path join "niks3-auth-token.*")
}

def run-niks3-pin [
  pins: record
  --server-url: oneof<string, nothing> = null
  --static-token: oneof<string, nothing> = null
  --auth-token-script: oneof<string, nothing> = null
  --legacy-auth-token-script: oneof<string, nothing> = null
  --niks3-bin: oneof<string, nothing> = null
  --stub-auth-token: string = ""
  --auth-stdout: oneof<string, nothing> = null
  --auth-exit-code: string = ""
  --auth-counter-file: string = ""
  --fail-push
  --multi-output
] {
  let log = ($env.TMPDIR | path join "calls.jsonl")
  rm -f $log
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)
  let base_env = {
    PATH: $path
    NIKS3_PIN_TEST_LOG: $log
    PINS: ($pins | to json)
    NIKS3_PIN_FAIL_PUSH: (if $fail_push { "1" } else { "" })
    NIKS3_PIN_MULTI_OUTPUT: (if $multi_output { "1" } else { "" })
    NIKS3_PIN_AUTH_TOKEN: $stub_auth_token
    NIKS3_PIN_AUTH_COUNTER_FILE: $auth_counter_file
    NIKS3_PIN_AUTH_EXIT_CODE: $auth_exit_code
  }
  let optional_env = (
    {
      NIKS3_SERVER_URL: $server_url
      NIKS3_AUTH_TOKEN: $static_token
      NIKS3_AUTH_TOKEN_SCRIPT: $auth_token_script
      AUTH_TOKEN_SCRIPT: $legacy_auth_token_script
      NIKS3_BIN: $niks3_bin
      NIKS3_PIN_AUTH_STDOUT: $auth_stdout
    }
    | transpose key value
    | where $it.value != null
    | reduce --fold {} {|row, acc| $acc | insert $row.key $row.value }
  )
  let run_env = ($base_env | merge $optional_env)

  hide-env -i NIKS3_SERVER_URL NIKS3_BIN NIKS3_AUTH_TOKEN
  hide-env -i NIKS3_AUTH_TOKEN_SCRIPT AUTH_TOKEN_SCRIPT NIKS3_AUTH_TOKEN_FILE
  hide-env -i NIKS3_PIN_AUTH_STDOUT NIKS3_PIN_AUTH_TOKEN_PREFIX NIKS3_STUB_NAME

  let result = (
    with-env $run_env {
      if ($SCRIPT | path exists) {
        run-script $SCRIPT
      } else {
        ^niks3-pin | complete
      }
    }
  )
  let calls = if ($log | path exists) {
    open --raw $log | lines | each {|line| $line | from json }
  } else {
    []
  }

  {
    result: $result
    calls: $calls
  }
}

def assert-single-pin [
  out: record
  expected_cmds: list<string>
  server_url: string
  token: string
] {
  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.result.stderr ""
  assert (not ($out.result.stdout | str contains $token))
  assert (not ($out.result.stderr | str contains $token))
  assert equal ($out.calls | get cmd) $expected_cmds

  let nix_call = $out.calls.0
  let niks3_calls = ($out.calls | last 2)
  let push_call = $niks3_calls.0
  let pin_call = $niks3_calls.1
  let token_file = $push_call.flag_token_file

  assert equal $nix_call {
    cmd: "nix"
    args: [
      "build"
      ".#default"
      "--no-link"
      "--print-out-paths"
      "--print-build-logs"
    ]
    token_files_present: []
    has_auth_token_env: false
  }
  assert ($token_file | is-not-empty)
  assert equal $push_call {
    cmd: "niks3"
    args: [
      "push"
      "--server-url"
      $server_url
      "--auth-token-path"
      $token_file
      "/nix/store/stub-default"
    ]
    flag_token_file: $token_file
    env_token_file: ""
    has_auth_token_env: false
    token_exists: true
    token_mode: "rw-------"
    token_content: $token
  }
  assert equal $pin_call {
    cmd: "niks3"
    args: [
      "pins"
      "create"
      "--server-url"
      $server_url
      "app-main"
      "/nix/store/stub-default"
    ]
    flag_token_file: ""
    env_token_file: $token_file
    has_auth_token_env: false
    token_exists: true
    token_mode: "rw-------"
    token_content: $token
  }
  assert (not ($token_file | path exists))
  assert equal (remaining-token-files) []
}

# --------------------------------------------------------------------------------------------------
# Pinning
# --------------------------------------------------------------------------------------------------

def "test pins store path and protects token lifecycle" [] {
  let token = "secret-oidc-token-42"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script (auth-stub)
      --stub-auth-token $token
  )

  assert-single-pin $out ["nix" "auth" "niks3" "niks3"] $DEFAULT_SERVER_URL $token
}

def "test pins store path with static token and custom server URL" [] {
  let token = "secret-static-token-99"
  let server_url = "https://cache.example.test"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --server-url $"  ($server_url)\n"
      --static-token $"  ($token)\n"
  )

  assert-single-pin $out ["nix" "niks3" "niks3"] $server_url $token
}

def "test prefers new auth token script over legacy variable" [] {
  let primary_token = "primary-oidc-token"
  let legacy_token = "legacy-oidc-token"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script $"env NIKS3_PIN_AUTH_TOKEN=($primary_token) (auth-stub)"
      --legacy-auth-token-script $"env NIKS3_PIN_AUTH_TOKEN=($legacy_token) (auth-stub)"
  )

  assert-single-pin $out ["nix" "auth" "niks3" "niks3"] $DEFAULT_SERVER_URL $primary_token
}

def "test uses explicit niks3 bin and legacy auth command with arguments" [] {
  let token = "test-oidc-token-from-command"
  let custom_bin = ($env.NU_TEST_STUBS | path join "custom-niks3")

  let out = (
    run-niks3-pin {app-v1: ".#default.out"}
      --legacy-auth-token-script $"env NIKS3_PIN_AUTH_TOKEN=($token) (auth-stub)"
      --niks3-bin $custom_bin
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.result.stderr ""
  assert equal ($out.calls | get cmd) ["nix" "auth" "custom-niks3" "custom-niks3"]

  let push_call = $out.calls.2
  let pin_call = $out.calls.3
  let token_file = $push_call.flag_token_file

  assert ($token_file | is-not-empty)
  assert equal $push_call.args [
    "push"
    "--server-url"
    $DEFAULT_SERVER_URL
    "--auth-token-path"
    $token_file
    "/nix/store/stub-default-out"
  ]
  assert equal $push_call.token_content $token
  assert equal $pin_call.args [
    "pins"
    "create"
    "--server-url"
    $DEFAULT_SERVER_URL
    "app-v1"
    "/nix/store/stub-default-out"
  ]
  assert equal $pin_call.env_token_file $token_file
  assert equal $pin_call.token_content $token
  assert equal (remaining-token-files) []
}

def "test fetches fresh token after each nix build for multiple pins" [] {
  let counter = ($env.TMPDIR | path join "auth-count")

  let out = (
    run-niks3-pin {
      first: ".#a"
      second: ".#b"
    }
      --auth-token-script (auth-stub)
      --auth-counter-file $counter
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal ($out.calls | get cmd) [
    "nix"
    "auth"
    "niks3"
    "niks3"
    "nix"
    "auth"
    "niks3"
    "niks3"
  ]

  let first_nix = $out.calls.0
  let first_push = $out.calls.2
  let first_pin = $out.calls.3
  let second_nix = $out.calls.4
  let second_push = $out.calls.6
  let second_pin = $out.calls.7

  assert equal $first_nix.token_files_present []
  assert equal $second_nix.token_files_present []
  assert ($first_push.flag_token_file != $second_push.flag_token_file)
  assert equal $first_push.token_content "test-oidc-token-1"
  assert equal $first_pin.token_content "test-oidc-token-1"
  assert equal $first_pin.env_token_file $first_push.flag_token_file
  assert equal $second_push.token_content "test-oidc-token-2"
  assert equal $second_pin.token_content "test-oidc-token-2"
  assert equal $second_pin.env_token_file $second_push.flag_token_file
  assert equal (remaining-token-files) []
}

def "test removes token file when niks3 push fails" [] {
  let token = "secret-oidc-token-fail-push"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script (auth-stub)
      --stub-auth-token $token
      --fail-push
  )

  assert ($out.result.exit_code != 0)
  assert (not ($out.result.stdout | str contains $token))
  assert (not ($out.result.stderr | str contains $token))

  let token_file = $out.calls.2.flag_token_file
  assert ($token_file | is-not-empty)
  assert (not ($token_file | path exists))
  assert equal (remaining-token-files) []
}

# --------------------------------------------------------------------------------------------------
# Guards
# --------------------------------------------------------------------------------------------------

def "test rejects invalid auth configuration" [] {
  let exclusive_err = "NIKS3_AUTH_TOKEN and NIKS3_AUTH_TOKEN_SCRIPT are mutually exclusive.\n"
  let missing_err = "Either NIKS3_AUTH_TOKEN or NIKS3_AUTH_TOKEN_SCRIPT must be set.\n"
  let cases = [
    {
      name: "both-token-and-script"
      static_token: "leaked-static-token"
      auth_token_script: (auth-stub)
      legacy_auth_token_script: null
      stderr: $exclusive_err
    }
    {
      name: "both-token-and-legacy-script"
      static_token: "leaked-static-token"
      auth_token_script: null
      legacy_auth_token_script: (auth-stub)
      stderr: $exclusive_err
    }
    {
      name: "neither-set"
      static_token: null
      auth_token_script: null
      legacy_auth_token_script: null
      stderr: $missing_err
    }
    {
      name: "empty-strings"
      static_token: ""
      auth_token_script: ""
      legacy_auth_token_script: ""
      stderr: $missing_err
    }
    {
      name: "whitespace-only"
      static_token: "  \t  "
      auth_token_script: " \t "
      legacy_auth_token_script: "   "
      stderr: $missing_err
    }
  ]

  for case in $cases {
    let out = (
      run-niks3-pin {app-main: ".#default"}
        --static-token $case.static_token
        --auth-token-script $case.auth_token_script
        --legacy-auth-token-script $case.legacy_auth_token_script
    )

    assert equal $out.result.exit_code 1 $case.name
    assert equal $out.result.stdout "" $case.name
    assert equal $out.result.stderr $case.stderr $case.name
    assert (not ($out.result.stdout | str contains "leaked")) $case.name
    assert (not ($out.result.stderr | str contains "leaked")) $case.name
    assert equal $out.calls [] $case.name
    assert equal (remaining-token-files) [] $case.name
  }
}

def "test rejects multi-output nix build before auth and niks3" [] {
  let token = "test-oidc-token"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script (auth-stub)
      --stub-auth-token $token
      --multi-output
  )

  let expected_err = "Expected a single output path for .#default, got 2. Select one output such as .#default.out.\n"
  assert equal $out.result.exit_code 1
  assert equal $out.result.stdout ""
  assert equal $out.result.stderr $expected_err
  assert equal ($out.calls | get cmd) ["nix"]
  assert equal (remaining-token-files) []
}

def "test rejects auth token errors without leaking output" [] {
  let invalid_err = "Auth token script did not return a valid token.\n"
  let cases = [
    {
      name: "failing-script"
      payload: "leaked-secret-from-failing-script"
      exit_code: "1"
      stderr: "Failed to obtain niks3 auth token.\n"
    }
    {
      name: "invalid-json"
      payload: "{not-json leaked-invalid"
      exit_code: ""
      stderr: $invalid_err
    }
    {
      name: "non-record-json"
      payload: '["leaked-array"]'
      exit_code: ""
      stderr: $invalid_err
    }
    {
      name: "missing-token"
      payload: '{"other":"leaked-missing"}'
      exit_code: ""
      stderr: $invalid_err
    }
    {
      name: "empty-token"
      payload: '{"token":""}'
      exit_code: ""
      stderr: $invalid_err
    }
    {
      name: "non-string-token"
      payload: '{"token":12345}'
      exit_code: ""
      stderr: $invalid_err
    }
  ]

  for case in $cases {
    let out = (
      run-niks3-pin {app-main: ".#default"}
        --auth-token-script (auth-stub)
        --auth-stdout $case.payload
        --auth-exit-code $case.exit_code
    )

    assert equal $out.result.exit_code 1 $case.name
    assert equal $out.result.stdout "" $case.name
    assert equal $out.result.stderr $case.stderr $case.name
    assert (not ($out.result.stdout | str contains "leaked")) $case.name
    assert (not ($out.result.stderr | str contains "leaked")) $case.name
    assert equal ($out.calls | get cmd) ["nix" "auth"] $case.name
    assert equal (remaining-token-files) [] $case.name
  }
}
