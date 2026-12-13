# ==================================================================================================
# niks3-pin Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../../scripts/niks3-pin.nu"

def auth-stub [] {
  $env.NU_TEST_STUBS | path join "auth-token"
}

def remaining-token-files [] {
  glob ($env.TMPDIR | path join "niks3-auth-token.*")
}

def run-niks3-pin [
  pins: record
  --auth-token-script: string = ""
  --auth-token: string = ""
  --auth-stdout: oneof<string, nothing> = null
  --auth-exit-code: string = ""
  --auth-counter-file: string = ""
  --server-url: string = ""
  --niks3-bin: string = ""
  --fail-push
  --multi-output
] {
  let log = ($env.TMPDIR | path join "calls.jsonl")
  rm --force $log
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)
  let base_env = {
    PATH: $path
    NIKS3_PIN_TEST_LOG: $log
    PINS: ($pins | to json)
    AUTH_TOKEN_SCRIPT: $auth_token_script
    SERVER_URL: $server_url
    NIKS3_BIN: $niks3_bin
    NIKS3_PIN_FAIL_PUSH: (if $fail_push { "1" } else { "" })
    NIKS3_PIN_MULTI_OUTPUT: (if $multi_output { "1" } else { "" })
    NIKS3_PIN_AUTH_TOKEN: $auth_token
    NIKS3_PIN_AUTH_COUNTER_FILE: $auth_counter_file
    NIKS3_PIN_AUTH_EXIT_CODE: $auth_exit_code
  }
  let run_env = if $auth_stdout != null {
    $base_env | insert NIKS3_PIN_AUTH_STDOUT $auth_stdout
  } else {
    $base_env
  }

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

def "test defaults server url and protects token lifecycle" [] {
  let token = "secret-oidc-token-42"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script (auth-stub)
      --auth-token $token
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.result.stderr ""
  assert (not ($out.result.stdout | str contains $token))
  assert (not ($out.result.stderr | str contains $token))
  assert equal ($out.calls | get cmd) ["nix" "auth" "niks3" "niks3"]

  let nix_call = $out.calls.0
  let push_call = $out.calls.2
  let pin_call = $out.calls.3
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
  }
  assert ($token_file | is-not-empty)
  assert equal $push_call.args [
    "push"
    "--server-url"
    "https://niks3.hakula.xyz"
    "--auth-token-path"
    $token_file
    "/nix/store/stub-default"
  ]
  assert equal $push_call.token_exists true
  assert equal $push_call.token_mode "rw-------"
  assert equal $push_call.token_content $token
  assert equal $pin_call.args [
    "pins"
    "create"
    "--server-url"
    "https://niks3.hakula.xyz"
    "app-main"
    "/nix/store/stub-default"
  ]
  assert equal $pin_call.env_token_file $token_file
  assert equal $pin_call.token_exists true
  assert equal $pin_call.token_mode "rw-------"
  assert equal $pin_call.token_content $token
  assert (not ($token_file | path exists))
  assert equal (remaining-token-files) []
}

def "test uses explicit server url niks3 bin and auth command with arguments" [] {
  let token = "test-oidc-token-from-command"
  let custom_bin = ($env.NU_TEST_STUBS | path join "custom-niks3")

  let out = (
    run-niks3-pin {app-v1: ".#default.out"}
      --auth-token-script $"env NIKS3_PIN_AUTH_TOKEN=($token) (auth-stub)"
      --server-url "https://cache.example.com"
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
    "https://cache.example.com"
    "--auth-token-path"
    $token_file
    "/nix/store/stub-default-out"
  ]
  assert equal $push_call.token_content $token
  assert equal $pin_call.args [
    "pins"
    "create"
    "--server-url"
    "https://cache.example.com"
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
      --server-url "https://cache.example.com"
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
      --auth-token $token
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

def "test rejects multi-output nix build before auth and niks3" [] {
  let token = "test-oidc-token"

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script (auth-stub)
      --auth-token $token
      --multi-output
  )

  let expected_err = (
    "Expected a single output path for .#default, got 2. "
    + "Select one output such as .#default.out.\n"
  )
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
