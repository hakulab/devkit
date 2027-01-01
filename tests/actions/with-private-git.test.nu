# ==================================================================================================
# With Private Git Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../.github/actions/with-private-git/with-private-git.nu"

def run-with-private-git [
  command: string
  private_repos: string
  --owner: string = "org"
  --token: string = "ghs_test_token"
  --extra-env: record = {}
] {
  let run_env = (
    {
      COMMAND: $command
      PRIVATE_REPOS: $private_repos
      PRIVATE_REPO_OWNER: $owner
      PRIVATE_REPO_TOKEN: $token
    }
    | merge $extra_env
  )

  with-env $run_env {
    if ($SCRIPT | path exists) {
      run-script $SCRIPT
    } else {
      ^with-private-git | complete
    }
  }
}

def "test authenticates exact repos and blocks prefix-colliding siblings" [] {
  let token = "ghs_test_token"
  let expected_b64 = ($"x-access-token:($token)" | encode base64)
  let expected_header = $"Authorization: basic ($expected_b64)"
  let out_file = ($env.TMPDIR | path join "probe.tsv")

  let cases = [
    {
      url: "https://github.com/org/foo"
      header: $expected_header
    }
    {
      url: "https://github.com/org/foo.git"
      header: $expected_header
    }
    {
      url: "https://github.com/org/foo-bar"
      header: ""
    }
    {
      url: "https://github.com/org/foo-bar.git"
      header: ""
    }
    {
      url: "https://github.com/other/bar"
      header: $expected_header
    }
    {
      url: "https://github.com/org/baz"
      header: $expected_header
    }
    {
      url: "https://github.com/org/bar"
      header: ""
    }
  ]

  let probe_cmd = (
    '
    {
      printf "existing\t%s\n" "$(git config --get test.existing || true)"
      printf "cargo_cli\t%s\n" "${CARGO_NET_GIT_FETCH_WITH_CLI:-}"
      while IFS= read -r url; do
        [ -n "$url" ] || continue
        printf "%s\t%s\n" "$url" "$(git config --get-urlmatch http.extraHeader "$url" || true)"
      done <<< "$PROBE_URLS"
    } > "$OUT_FILE"
    '
    | str dedent
  )

  let result = (
    run-with-private-git
      $probe_cmd
      "  foo, other/bar\n\n  baz  \n"
      --owner "org"
      --token $token
      --extra-env {
        OUT_FILE: $out_file
        PROBE_URLS: ($cases | get url | str join "\n")
        GIT_CONFIG_COUNT: "1"
        GIT_CONFIG_KEY_0: "test.existing"
        GIT_CONFIG_VALUE_0: "preserved"
      }
  )

  assert equal $result.exit_code 0
  assert equal $result.stderr ""
  assert equal ($result.stdout | lines) [
    $"::add-mask::($expected_b64)"
    $"::add-mask::($expected_header)"
  ]

  let rows = (
    open --raw $out_file
    | lines
    | each {|line|
      let parts = ($line | split row "\t")
      {
        key: $parts.0
        val: ($parts | get -o 1 | default "")
      }
    }
  )
  let expected_rows = (
    [
      {
        key: "existing"
        val: "preserved"
      }
      {
        key: "cargo_cli"
        val: "true"
      }
    ]
    | append (
      $cases
      | each {|case|
        {
          key: $case.url
          val: $case.header
        }
      }
    )
  )

  assert equal $rows $expected_rows
}

def "test propagates non-zero exit code from command" [] {
  let authed = (run-with-private-git "exit 42" "alpha" --extra-env { GIT_CONFIG_COUNT: "" })
  assert equal $authed.exit_code 42
  assert equal $authed.stderr ""

  let unauthed = (run-with-private-git "exit 7" "  \n , " --token "")
  assert equal $unauthed.exit_code 7
  assert equal $unauthed.stdout ""
  assert equal $unauthed.stderr ""
}

def "test fails fast when token is empty" [] {
  let result = (run-with-private-git "echo should-not-run" "alpha" --token "")

  assert equal $result {
    exit_code: 1
    stdout: "::error::private-repos requires a token. Pass CI_APP_ID and CI_APP_PRIVATE_KEY.\n"
    stderr: ""
  }
}
