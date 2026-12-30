# ==================================================================================================
# Fetch Cargo Deps Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../.github/actions/fetch-cargo-deps/fetch-cargo-deps.nu"

def run-fetch-cargo-deps [
  private_repos: string
  probe_urls: list<string>
  --owner: string = "org"
  --token: string = "ghs_test_token"
  --dev-shell: string = "."
  --extra-env: record = {}
] {
  let out_file = ($env.TMPDIR | path join "nix-probe.json")
  let meta_file = ($env.TMPDIR | path join "nix-meta.json")

  let base_env = {
    PATH: ($env.PATH | prepend $env.NU_TEST_STUBS)
    PRIVATE_REPOS: $private_repos
    PRIVATE_REPO_OWNER: $owner
    PRIVATE_REPO_TOKEN: $token
    DEV_SHELL: $dev_shell
    STUB_OUT_FILE: $out_file
    STUB_META_FILE: $meta_file
    STUB_PROBE_URLS: ($probe_urls | str join "\n")
  }
  let run_env = ($base_env | merge $extra_env)

  let result = (
    with-env $run_env {
      if ($SCRIPT | path exists) {
        run-script $SCRIPT
      } else {
        ^fetch-cargo-deps | complete
      }
    }
  )

  {
    result: $result
    meta: (open $meta_file)
    probes: (open $out_file)
  }
}

def "test authenticates exact repos and blocks prefix-colliding siblings" [] {
  let token = "ghs_test_token"
  let expected_b64 = ($"x-access-token:($token)" | encode base64)
  let expected_header = $"Authorization: basic ($expected_b64)"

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

  let out = (
    run-fetch-cargo-deps
      "  foo, other/bar\n\n  baz  \n"
      ($cases | get url)
      --owner "org"
      --token $token
  )

  assert equal $out.result.exit_code 0
  assert equal $out.result.stderr ""
  assert equal ($out.result.stdout | lines) [
    $"::add-mask::($expected_b64)"
    $"::add-mask::($expected_header)"
  ]
  assert equal $out.meta {
    args: "develop . -c cargo fetch --locked"
    cargo_cli: "true"
    existing: ""
  }
  assert equal $out.probes $cases
}

def "test preserves existing git config count and passes dev shell" [] {
  let token = "ghs_msrv_token"
  let expected_b64 = ($"x-access-token:($token)" | encode base64)
  let expected_header = $"Authorization: basic ($expected_b64)"

  let out = (
    run-fetch-cargo-deps
      "alpha"
      ["https://github.com/org/alpha"]
      --owner "org"
      --token $token
      --dev-shell ".#msrv"
      --extra-env {
        GIT_CONFIG_COUNT: "1"
        GIT_CONFIG_KEY_0: "test.existing"
        GIT_CONFIG_VALUE_0: "preserved"
      }
  )

  assert equal $out.result.exit_code 0
  assert equal $out.result.stderr ""
  assert equal $out.meta {
    args: "develop .#msrv -c cargo fetch --locked"
    cargo_cli: "true"
    existing: "preserved"
  }
  assert equal $out.probes [
    {
      url: "https://github.com/org/alpha"
      header: $expected_header
    }
  ]
}
