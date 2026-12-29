# ==================================================================================================
# Parse Private Repos Tests
# ==================================================================================================

use std/assert

const SCRIPT = path self "../../.github/actions/setup-nix/parse-private-repos.sh"

def run-parse-private-repos [
  private_repos: string
  --app-id: string = "12345"
  --app-private-key: string = "test-private-key"
  --initial-output: string = ""
] {
  let run_dir = (mktemp -d --tmpdir-path $env.TMPDIR)
  let output_file = ($run_dir | path join "github-output")
  $initial_output | save --raw $output_file

  let result = (
    with-env {
      PRIVATE_REPOS: $private_repos
      APP_ID: $app_id
      APP_PRIVATE_KEY: $app_private_key
      GITHUB_OUTPUT: $output_file
    } {
      if ($SCRIPT | path exists) {
        ^bash $SCRIPT | complete
      } else {
        ^parse-private-repos | complete
      }
    }
  )

  {
    result: $result
    output: (open --raw $output_file)
  }
}

def "test parses valid owner and repository entries" [] {
  let cases = [
    {
      name: "standard owner and repo"
      raw: "acme/alpha"
      owner: "acme"
      repositories: "alpha"
    }
    {
      name: "single-character owner"
      raw: "a/alpha"
      owner: "a"
      repositories: "alpha"
    }
    {
      name: "leading-dot repository"
      raw: "acme/.github"
      owner: "acme"
      repositories: ".github"
    }
  ]

  for case in $cases {
    let out = (run-parse-private-repos $case.raw)
    let expected = $"owner=($case.owner)\nrepositories=($case.repositories)\n"

    assert equal $out.result {
      exit_code: 0
      stdout: ""
      stderr: ""
    } $case.name
    assert equal $out.output $expected $case.name
  }
}

def "test splits mixed delimiters and deduplicates in order" [] {
  let raw = (
    "  acme-1/beta.nix, acme-1/alpha_2\r\n\r\n\t"
    + "acme-1/beta.nix\n , acme-1/gamma-3 , acme-1/beta, acme-1/nix"
    + " , acme-1/alpha_2, acme-1/nix  "
  )
  let key = "-----BEGIN PRIVATE KEY-----\nline1\n-----END PRIVATE KEY-----\n"
  let prefix = "existing=1\n"
  let expected = $"($prefix)owner=acme-1\nrepositories=beta.nix,alpha_2,gamma-3,beta,nix\n"

  let out = (run-parse-private-repos $raw --app-private-key $key --initial-output $prefix)

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  assert equal $out.output $expected
}

def "test rejects missing or whitespace-only app credentials" [] {
  let expected = (
    [
      "::error::private-repos requires app-id and app-private-key"
      "(CI_APP_ID and CI_APP_PRIVATE_KEY secrets)"
    ]
    | str join " "
  )

  let cases = [
    {
      name: "missing app-id"
      id: ""
      key: "test-private-key"
    }
    {
      name: "whitespace-only app-id"
      id: " \t\r\n"
      key: "test-private-key"
    }
    {
      name: "missing app-private-key"
      id: "12345"
      key: ""
    }
    {
      name: "whitespace-only app-private-key"
      id: "12345"
      key: " \t\r\n"
    }
  ]

  for case in $cases {
    let out = (run-parse-private-repos "acme/alpha" --app-id $case.id --app-private-key $case.key)

    assert equal $out.result {
      exit_code: 1
      stdout: $"($expected)\n"
      stderr: ""
    } $case.name
    assert equal $out.output "" $case.name
  }
}

def "test rejects empty or delimiter-only private-repos" [] {
  let expected = "::error::private-repos must list at least one '<owner>/<repo>' entry"
  let cases = [
    {
      name: "empty string"
      raw: ""
    }
    {
      name: "whitespace only"
      raw: "  \t\r\n  "
    }
    {
      name: "commas and whitespace only"
      raw: ",,, , \n\t,"
    }
  ]

  for case in $cases {
    let out = (run-parse-private-repos $case.raw)

    assert equal $out.result {
      exit_code: 1
      stdout: $"($expected)\n"
      stderr: ""
    } $case.name
    assert equal $out.output "" $case.name
  }
}

def "test rejects malformed entries" [] {
  let cases = [
    {
      name: "bare repo"
      entry: "alpha"
    }
    {
      name: "extra slash"
      entry: "acme/alpha/extra"
    }
    {
      name: "dot repo"
      entry: "acme/."
    }
    {
      name: "double-dot repo"
      entry: "acme/.."
    }
    {
      name: "leading hyphen in owner"
      entry: "-acme/alpha"
    }
    {
      name: "trailing hyphen in owner"
      entry: "acme-/alpha"
    }
    {
      name: "underscore in owner"
      entry: "acme_org/alpha"
    }
    {
      name: "dot in owner"
      entry: "acme.org/alpha"
    }
    {
      name: "missing owner"
      entry: "/alpha"
    }
    {
      name: "missing repo"
      entry: "acme/"
    }
    {
      name: "invalid character in repo"
      entry: "acme/alpha$"
    }
    {
      name: "non-ASCII character in repo"
      entry: "acme/café"
    }
  ]

  for case in $cases {
    let out = (run-parse-private-repos $case.entry)

    assert equal $out.result {
      exit_code: 1
      stdout: $"::error::Invalid private-repos entry '($case.entry)': expected '<owner>/<repo>'\n"
      stderr: ""
    } $case.name
    assert equal $out.output "" $case.name
  }
}

def "test rejects entries with different owners" [] {
  let out = (run-parse-private-repos "acme/alpha, other/gamma")

  assert equal $out.result {
    exit_code: 1
    stdout: "::error::private-repos entries must share one owner: got 'acme' and 'other'\n"
    stderr: ""
  }
  assert equal $out.output ""
}
