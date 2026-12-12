# ==================================================================================================
# niks3-pin Tests
# ==================================================================================================

use std/assert
use std-rfc/str

const SCRIPT = path self "../../../scripts/niks3-pin.nu"

def write-auth-script [
  name: string
  body: string
] {
  let path = ($env.TMPDIR | path join $name)
  let log_block = (
    '
    if ($env.NIKS3_PIN_TEST_LOG? | default "" | is-not-empty) {
      $"({cmd: "auth"} | to json --raw)\n" | save --append $env.NIKS3_PIN_TEST_LOG
    }
    '
    | str dedent
  )
  $"#!/usr/bin/env nu\n($log_block)\n($body)\n" | save --force $path
  ^chmod +x $path
  $path
}

def write-token-script [
  name: string
  token: string
] {
  let payload = ({token: $token} | to json --raw)
  write-auth-script $name $"print '($payload)'"
}

def remaining-token-files [] {
  glob ($env.TMPDIR | path join "niks3-auth-token.*")
}

def run-niks3-pin [
  pins: record
  --auth-token-script: string = ""
  --server-url: string = ""
  --niks3-bin: string = ""
  --fail-nix
  --fail-push
  --multi-output
] {
  let log = ($env.TMPDIR | path join "calls.jsonl")
  rm --force $log
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)

  let result = (
    with-env {
      PATH: $path
      NIKS3_PIN_TEST_LOG: $log
      PINS: ($pins | to json)
      AUTH_TOKEN_SCRIPT: $auth_token_script
      SERVER_URL: $server_url
      NIKS3_BIN: $niks3_bin
      NIKS3_PIN_FAIL_NIX: (if $fail_nix { "1" } else { "" })
      NIKS3_PIN_FAIL_PUSH: (if $fail_push { "1" } else { "" })
      NIKS3_PIN_MULTI_OUTPUT: (if $multi_output { "1" } else { "" })
    } {
      if ($SCRIPT | path exists) {
        ^$nu.current-exe $SCRIPT | complete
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

def "test defaults server url and pins single entry" [] {
  let token = "test-oidc-token"
  let auth_script = (write-token-script "auth.nu" $token)

  let out = (run-niks3-pin {app-main: ".#default"} --auth-token-script $auth_script)

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.result.stderr ""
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
  assert equal $push_call.cmd "niks3"
  assert equal $push_call.args [
    "push"
    "--server-url"
    "https://niks3.hakula.xyz"
    "--auth-token-path"
    $token_file
    "/nix/store/stub-default"
  ]
  assert equal $pin_call.cmd "niks3"
  assert equal $pin_call.args [
    "pins"
    "create"
    "--server-url"
    "https://niks3.hakula.xyz"
    "app-main"
    "/nix/store/stub-default"
  ]
  assert equal $pin_call.env_token_file $token_file
  assert equal (remaining-token-files) []
}

def "test uses explicit server url and niks3 bin" [] {
  let token = "test-oidc-token"
  let auth_script = (write-token-script "auth.nu" $token)
  let real_stub = ($env.NU_TEST_STUBS | path join "niks3")
  let custom_bin = ($env.TMPDIR | path join "custom-niks3")
  (
    $"
    #!/usr/bin/env nu
    def --wrapped main [...args: string] {
      with-env {NIKS3_STUB_NAME: 'custom-niks3'} { ^'($real_stub)' ...$args }
    }
    "
    | str dedent
  )
  | save --force $custom_bin
  ^chmod +x $custom_bin

  let out = (
    run-niks3-pin {app-v1: ".#default.out"}
      --auth-token-script $auth_script
      --server-url "https://cache.example.com"
      --niks3-bin $custom_bin
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.result.stderr ""
  assert equal ($out.calls | get cmd) ["nix" "auth" "custom-niks3" "custom-niks3"]

  let push_call = $out.calls.2
  let pin_call = $out.calls.3
  let token_file = $push_call.flag_token_file

  assert equal $push_call.args [
    "push"
    "--server-url"
    "https://cache.example.com"
    "--auth-token-path"
    $token_file
    "/nix/store/stub-default-out"
  ]
  assert equal $pin_call.args [
    "pins"
    "create"
    "--server-url"
    "https://cache.example.com"
    "app-v1"
    "/nix/store/stub-default-out"
  ]
  assert equal $pin_call.env_token_file $token_file
}

def "test fetches fresh token after each nix build for multiple pins" [] {
  let counter = ($env.TMPDIR | path join "auth-count")
  let counter_body = (
    '
    let counter = "__COUNTER__"
    let n = if ($counter | path exists) {
      (open --raw $counter | into int) + 1
    } else {
      1
    }
    $"($n)" | save --force $counter
    print ({token: $"test-oidc-token-($n)"} | to json --raw)
    '
    | str dedent
    | str replace "__COUNTER__" $counter
  )
  let auth_script = (write-auth-script "auth-counter.nu" $counter_body)

  let out = (
    run-niks3-pin {
      first: ".#a"
      second: ".#b"
    }
      --auth-token-script $auth_script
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
  let first_token_file = $first_push.flag_token_file
  let second_token_file = $second_push.flag_token_file

  assert equal $first_nix.token_files_present []
  assert equal $second_nix.token_files_present []
  assert ($first_token_file != $second_token_file)
  assert equal $first_push.token_content "test-oidc-token-1"
  assert equal $first_pin.token_content "test-oidc-token-1"
  assert equal $first_pin.env_token_file $first_token_file
  assert equal $second_push.token_content "test-oidc-token-2"
  assert equal $second_pin.token_content "test-oidc-token-2"
  assert equal $second_pin.env_token_file $second_token_file

  let non_auth = ($out.calls | where cmd != "auth" | select cmd args)
  assert equal $non_auth [
    {
      cmd: "nix"
      args: ["build" ".#a" "--no-link" "--print-out-paths" "--print-build-logs"]
    }
    {
      cmd: "niks3"
      args: [
        "push"
        "--server-url"
        "https://cache.example.com"
        "--auth-token-path"
        $first_token_file
        "/nix/store/stub-a"
      ]
    }
    {
      cmd: "niks3"
      args: [
        "pins"
        "create"
        "--server-url"
        "https://cache.example.com"
        "first"
        "/nix/store/stub-a"
      ]
    }
    {
      cmd: "nix"
      args: ["build" ".#b" "--no-link" "--print-out-paths" "--print-build-logs"]
    }
    {
      cmd: "niks3"
      args: [
        "push"
        "--server-url"
        "https://cache.example.com"
        "--auth-token-path"
        $second_token_file
        "/nix/store/stub-b"
      ]
    }
    {
      cmd: "niks3"
      args: [
        "pins"
        "create"
        "--server-url"
        "https://cache.example.com"
        "second"
        "/nix/store/stub-b"
      ]
    }
  ]
  assert equal (remaining-token-files) []
}

def "test protects token file permissions content and cleanup" [] {
  let token = "secret-oidc-token-42"
  let auth_script = (write-token-script "auth.nu" $token)

  let out = (run-niks3-pin {app-main: ".#default"} --auth-token-script $auth_script)

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert (not ($out.result.stdout | str contains $token))
  assert (not ($out.result.stderr | str contains $token))

  let push_call = $out.calls.2
  let pin_call = $out.calls.3
  let token_file = $push_call.flag_token_file

  assert equal $push_call.token_exists true
  assert equal $push_call.token_mode "rw-------"
  assert equal $push_call.token_content $token
  assert equal $pin_call.token_exists true
  assert equal $pin_call.token_mode "rw-------"
  assert equal $pin_call.token_content $token
  assert (not ($token_file | path exists))
  assert equal (remaining-token-files) []
}

def "test removes token file when niks3 push fails" [] {
  let token = "secret-oidc-token-fail-push"
  let auth_script = (write-token-script "auth.nu" $token)

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script $auth_script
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

def "test stops before fetching token when nix build fails" [] {
  let token = "secret-oidc-token-fail-nix"
  let auth_script = (write-token-script "auth.nu" $token)

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script $auth_script
      --fail-nix
  )

  assert ($out.result.exit_code != 0)
  assert (not ($out.result.stdout | str contains $token))
  assert (not ($out.result.stderr | str contains $token))
  assert equal ($out.calls | get cmd) ["nix"]
  assert equal (remaining-token-files) []
}

def "test rejects multi-output nix build before auth and niks3" [] {
  let token = "test-oidc-token"
  let auth_script = (write-token-script "auth.nu" $token)

  let out = (
    run-niks3-pin {app-main: ".#default"}
      --auth-token-script $auth_script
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

def "test rejects missing auth token script" [] {
  let out = (run-niks3-pin {app-main: ".#default"})

  assert equal $out.result.exit_code 1
  assert equal $out.result.stdout ""
  assert equal $out.result.stderr "AUTH_TOKEN_SCRIPT must be set.\n"
  assert equal $out.calls []
}

def "test rejects failing auth token script without leaking output" [] {
  let leaked = "leaked-secret-from-failing-script"
  let auth_script = (
    write-auth-script "auth-fail.nu" $"print '($leaked)'\nexit 1"
  )

  let out = (run-niks3-pin {app-main: ".#default"} --auth-token-script $auth_script)

  assert equal $out.result.exit_code 1
  assert equal $out.result.stdout ""
  assert equal $out.result.stderr "Failed to obtain niks3 auth token.\n"
  assert (not ($out.result.stdout | str contains $leaked))
  assert (not ($out.result.stderr | str contains $leaked))
  assert equal ($out.calls | get cmd) ["nix" "auth"]
  assert equal (remaining-token-files) []
}

def "test rejects invalid auth token payloads without leaking output" [] {
  let cases = [
    {
      name: "invalid-json"
      payload: "{not-json leaked-invalid"
    }
    {
      name: "non-record-json"
      payload: '["leaked-array"]'
    }
    {
      name: "missing-token"
      payload: '{"other":"leaked-missing"}'
    }
    {
      name: "empty-token"
      payload: '{"token":""}'
    }
    {
      name: "non-string-token"
      payload: '{"token":12345}'
    }
  ]

  for case in $cases {
    let auth_script = (
      write-auth-script $"auth-($case.name).nu" $"print '($case.payload)'"
    )

    let out = (run-niks3-pin {app-main: ".#default"} --auth-token-script $auth_script)

    assert equal $out.result.exit_code 1 $case.name
    assert equal $out.result.stdout "" $case.name
    assert equal $out.result.stderr "Auth token script did not return a valid token.\n" $case.name
    assert (not ($out.result.stdout | str contains "leaked")) $case.name
    assert (not ($out.result.stderr | str contains "leaked")) $case.name
    assert equal ($out.calls | get cmd) ["nix" "auth"] $case.name
    assert equal (remaining-token-files) [] $case.name
  }
}
