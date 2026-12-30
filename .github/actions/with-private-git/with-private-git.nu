#!/usr/bin/env nu

# ==================================================================================================
# With Private Git
# ==================================================================================================

# Run `$env.COMMAND` with slash-bounded HTTP auth headers for `$env.PRIVATE_REPOS` so Git
# credentials stay off disk and out of `$GITHUB_ENV`.
def main [] {
  let owner = $env.PRIVATE_REPO_OWNER
  let repos = (
    $env.PRIVATE_REPOS?
    | default ""
    | lines
    | each {|line| $line | split row "," }
    | flatten
    | each {|entry| $entry | str trim }
    | where { $in | is-not-empty }
    | each {|entry| if ($entry | str contains "/") { $entry } else { $"($owner)/($entry)" } }
  )

  if ($repos | is-empty) {
    ^bash -euo pipefail -c $env.COMMAND
    return
  }

  let token = ($env.PRIVATE_REPO_TOKEN? | default "")
  if ($token | is-empty) {
    print (
      [
        "::error::private-repos is set but token is empty;"
        "pass CI_APP_ID and CI_APP_PRIVATE_KEY"
      ]
      | str join " "
    )
    exit 1
  }

  let auth_b64 = ($"x-access-token:($token)" | encode base64)
  let auth_header = $"Authorization: basic ($auth_b64)"
  print $"::add-mask::($auth_b64)"
  print $"::add-mask::($auth_header)"

  let start = ($env.GIT_CONFIG_COUNT? | default -e "0" | into int)
  let keys = (
    $repos
    | each {|repo|
      [
        $"http.https://github.com/($repo).extraHeader"
        $"http.https://github.com/($repo).git.extraHeader"
      ]
    }
    | flatten
  )
  let auth_env = (
    $keys
    | enumerate
    | reduce --fold {} {|item, acc|
      let idx = ($start + $item.index)
      $acc
      | insert $"GIT_CONFIG_KEY_($idx)" $item.item
      | insert $"GIT_CONFIG_VALUE_($idx)" $auth_header
    }
    | insert GIT_CONFIG_COUNT ($start + ($keys | length) | into string)
    | insert CARGO_NET_GIT_FETCH_WITH_CLI "true"
  )

  with-env $auth_env {
    ^bash -euo pipefail -c $env.COMMAND
  }
}
