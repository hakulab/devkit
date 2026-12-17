#!/usr/bin/env nu

# ==================================================================================================
# Update Nix Hashes
# ==================================================================================================

const DEFAULT_COMMIT_MESSAGE = "chore(nix): update package hashes"
const DEFAULT_BOT_NAME = "github-actions[bot]"
const DEFAULT_BOT_EMAIL = "41898282+github-actions[bot]@users.noreply.github.com"

def split-words [raw: string]: nothing -> list<string> {
  $raw
  | str trim
  | split row -r '\s+'
  | where ($it | is-not-empty)
}

def resolve-author-identity [
  override_name: string
  override_email: string
  app_slug: string
]: nothing -> record<name: string, email: string> {
  let name = if ($override_name | is-not-empty) {
    $override_name
  } else if ($app_slug | is-not-empty) {
    $"($app_slug)[bot]"
  } else {
    $DEFAULT_BOT_NAME
  }

  let email = if ($override_email | is-not-empty) {
    $override_email
  } else if ($app_slug | is-not-empty) {
    let bot_login = $"($app_slug)[bot]"
    let user = (^gh api $"users/($bot_login)" | from json)
    let user_id = ($user.id? | default null)
    if $user_id == null {
      error make {msg: $"GitHub API did not return a user ID for ($bot_login)"}
    }
    $"($user_id)+($bot_login)@users.noreply.github.com"
  } else {
    $DEFAULT_BOT_EMAIL
  }

  {
    name: $name
    email: $email
  }
}

# Refresh fixed-output derivation hashes for configured flake packages and push tracked changes.
def main [] {
  let pr_author = ($env.PR_AUTHOR? | default "" | str trim)
  let allowed_authors = (split-words ($env.ALLOWED_AUTHORS? | default ""))
  if ($allowed_authors | is-empty) or ($pr_author not-in $allowed_authors) {
    print $"::notice::Skipping nix-update because pull request author '($pr_author)' is not allowed"
    return
  }

  let token = ($env.GH_TOKEN? | default "" | str trim)
  if ($token | is-empty) {
    error make {
      msg: (
        "GH_TOKEN is required. Configure APP_ID and APP_PRIVATE_KEY, or TOKEN, "
        + "so pushed commits re-trigger pull_request CI"
      )
    }
  }

  let head_ref = ($env.HEAD_REF? | default "" | str trim)
  if ($head_ref | is-empty) {
    error make {msg: "HEAD_REF must be set to the pull request head branch"}
  }

  let packages = (split-words ($env.PACKAGES? | default ""))
  if ($packages | is-empty) {
    error make {msg: "PACKAGES must contain at least one flake package attribute"}
  }

  let extra_args = (split-words ($env.EXTRA_ARGS? | default ""))
  let override_name = ($env.COMMIT_AUTHOR_NAME? | default "" | str trim)
  let override_email = ($env.COMMIT_AUTHOR_EMAIL? | default "" | str trim)
  let app_slug = ($env.APP_SLUG? | default "" | str trim)
  let author = (resolve-author-identity $override_name $override_email $app_slug)

  let last_email = (^git log -1 --format=%ae | str trim)
  if $last_email == $author.email {
    print (
      $"::notice::Skipping nix-update because HEAD commit author ($last_email) "
      + "already matches bot email"
    )
    return
  }

  for pkg in $packages {
    do {
      hide-env GH_TOKEN
      (
        ^nix-update
          --flake
          --version=skip
          ...$extra_args
          $pkg
      )
    }
  }

  let diff_result = (^git diff --quiet | complete)
  if $diff_result.exit_code == 0 {
    print "::notice::No tracked files changed after running nix-update"
    return
  }
  if $diff_result.exit_code != 1 {
    error make {msg: $"git diff failed with exit code ($diff_result.exit_code)"}
  }

  let raw_message = ($env.COMMIT_MESSAGE? | default "" | str trim)
  let commit_message = if ($raw_message | is-not-empty) {
    $raw_message
  } else {
    $DEFAULT_COMMIT_MESSAGE
  }

  ^git add -u
  with-env {
    GIT_AUTHOR_NAME: $author.name
    GIT_AUTHOR_EMAIL: $author.email
    GIT_COMMITTER_NAME: $author.name
    GIT_COMMITTER_EMAIL: $author.email
  } {
    ^git commit -m $commit_message
  }

  let server_url = (
    $env.GITHUB_SERVER_URL?
    | default "https://github.com"
    | str trim -r -c "/"
  )
  let auth_header = (
    $"x-access-token:($token)"
    | encode base64
  )
  if ($env.GITHUB_ACTIONS? | default "") == "true" {
    print $"::add-mask::($auth_header)"
  }

  with-env {
    GIT_CONFIG_COUNT: "1"
    GIT_CONFIG_KEY_0: $"http.($server_url)/.extraheader"
    GIT_CONFIG_VALUE_0: $"AUTHORIZATION: basic ($auth_header)"
  } {
    ^git push origin $"HEAD:refs/heads/($head_ref)"
  }
}
