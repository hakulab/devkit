# ==================================================================================================
# Configure Private Access Tests
# ==================================================================================================

use std/assert

const SCRIPT = path self "../../.github/actions/setup-nix/configure-private-access.sh"

def run-configure-private-access [
  token: string
  --nix-config: string
  --initial-env: string = ""
] {
  let run_dir = (mktemp -d --tmpdir-path $env.TMPDIR)
  let env_file = ($run_dir | path join "github-env")
  $initial_env | save --raw $env_file

  let base_env = {
    PRIVATE_FLAKE_TOKEN: $token
    GITHUB_ENV: $env_file
  }
  let run_env = if $nix_config != null {
    $base_env | insert NIX_CONFIG $nix_config
  } else {
    $base_env
  }

  let result = (
    do {
      hide-env -i NIX_CONFIG
      with-env $run_env {
        if ($SCRIPT | path exists) {
          ^bash $SCRIPT | complete
        } else {
          ^configure-private-access | complete
        }
      }
    }
  )

  {
    result: $result
    env_output: (open --raw $env_file)
  }
}

def parse-heredoc [raw: string]: nothing -> record<delimiter: string, body: list<string>> {
  assert ($raw | str ends-with "\n") $"expected heredoc to end with a newline, got: ($raw)"

  let lines = ($raw | lines)
  assert (($lines | length) >= 3) $"expected heredoc with at least 3 lines, got: ($raw)"

  let header = ($lines | first)
  let parsed = (
    $header
    | parse --regex '^NIX_CONFIG<<(?<delimiter>NIX_CONFIG_EOF_[0-9a-f]{32})$'
  )
  assert equal ($parsed | length) 1 $"unexpected GITHUB_ENV header: ($header)"

  let delimiter = ($parsed | first | get delimiter)
  assert equal ($lines | last) $delimiter "closing delimiter should match header"

  {
    delimiter: $delimiter
    body: ($lines | skip 1 | drop 1)
  }
}

def "test writes access-tokens when nix config is unset" [] {
  let out = (run-configure-private-access "ghs_example_token")

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  let block = (parse-heredoc $out.env_output)
  assert equal $block.body [
    "access-tokens = github.com=ghs_example_token"
  ]
}

def "test preserves multiline nix config and appends to existing env" [] {
  let token = "ghs_example_token"
  let existing = "experimental-features = nix-command flakes\nmax-jobs = 4"
  let prefix = "EXISTING=1\n"

  let out = (run-configure-private-access $token --nix-config $existing --initial-env $prefix)

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  assert ($out.env_output | str starts-with $prefix)
  let appended = ($out.env_output | str substring ($prefix | str length)..)
  let block = (parse-heredoc $appended)
  assert equal $block.body [
    "experimental-features = nix-command flakes"
    "max-jobs = 4"
    $"access-tokens = github.com=($token)"
  ]
}

def "test generates distinct heredoc delimiters across runs" [] {
  let first = (run-configure-private-access "ghs_example_token")
  let second = (run-configure-private-access "ghs_example_token")

  assert equal $first.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  assert equal $second.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  let first_block = (parse-heredoc $first.env_output)
  let second_block = (parse-heredoc $second.env_output)
  let msg = $"expected distinct heredoc delimiters, got: ($first_block.delimiter)"
  assert ($first_block.delimiter != $second_block.delimiter) $msg
}
