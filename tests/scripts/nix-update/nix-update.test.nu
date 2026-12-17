# ==================================================================================================
# nix-update Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../../scripts/nix-update.nu"
const DEFAULT_BOT_NAME = "github-actions[bot]"
const DEFAULT_BOT_EMAIL = "41898282+github-actions[bot]@users.noreply.github.com"

# --------------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------------

def setup-repo [
  --case-dir: string = "repo"
  --branch: string = "renovate/deps"
  --initial-author-name: string = "Renovate Bot"
  --initial-author-email: string = "29139614+renovate[bot]@users.noreply.github.com"
] {
  let root = ($env.TMPDIR | path join $case_dir)
  let remote = ($root | path join "remote.git")
  let work = ($root | path join "work")
  mkdir $remote $work

  ^git init --bare --initial-branch=main $remote | ignore
  ^git init --initial-branch=main $work | ignore
  ^git -C $work remote add origin $remote | ignore

  "hash-a = \"sha256-old-a\";\n" | save --force ($work | path join "pkg-a.nix")
  "hash-b = \"sha256-old-b\";\n" | save --force ($work | path join "pkg-b.nix")

  with-env {
    GIT_AUTHOR_NAME: $initial_author_name
    GIT_AUTHOR_EMAIL: $initial_author_email
    GIT_COMMITTER_NAME: $initial_author_name
    GIT_COMMITTER_EMAIL: $initial_author_email
  } {
    ^git -C $work add pkg-a.nix pkg-b.nix | ignore
    ^git -C $work commit -m "chore(deps): update lockfile" | ignore
  }

  ^git -C $work checkout -b $branch | ignore
  ^git -C $work push -u origin $branch | ignore

  {
    root: $root
    remote: $remote
    work: $work
    branch: $branch
  }
}

def run-nix-update [
  repo: record
  --packages: string = "default"
  --extra-args: string = ""
  --allowed-authors: string = "renovate[bot]"
  --pr-author: string = "renovate[bot]"
  --commit-message: string = "chore(nix): update package hashes"
  --commit-author-name: string = ""
  --commit-author-email: string = ""
  --app-slug: string = ""
  --head-ref: string = ""
  --gh-token: string = "ghs_test_token"
  --actions: record = {}
  --gh-responses: record = {}
] {
  let log = ($repo.root | path join "calls.jsonl")
  rm -f $log

  let effective_head_ref = if $head_ref != "" { $head_ref } else { $repo.branch }
  let script_bin = if ($SCRIPT | path exists) {
    null
  } else {
    which nix-update | get 0.path
  }
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)

  let result = (
    with-env {
      PATH: $path
      NIX_UPDATE_TEST_LOG: $log
      NIX_UPDATE_TEST_ACTIONS: ($actions | to json --raw)
      NIX_UPDATE_TEST_GH_RESPONSES: ($gh_responses | to json --raw)
      PACKAGES: $packages
      EXTRA_ARGS: $extra_args
      ALLOWED_AUTHORS: $allowed_authors
      PR_AUTHOR: $pr_author
      COMMIT_MESSAGE: $commit_message
      COMMIT_AUTHOR_NAME: $commit_author_name
      COMMIT_AUTHOR_EMAIL: $commit_author_email
      APP_SLUG: $app_slug
      HEAD_REF: $effective_head_ref
      GH_TOKEN: $gh_token
    } {
      cd $repo.work
      if $script_bin == null {
        run-script $SCRIPT
      } else {
        ^$script_bin | complete
      }
    }
  )

  let calls = if ($log | path exists) {
    open --raw $log | from json --objects
  } else {
    []
  }

  {
    result: $result
    calls: $calls
  }
}

# --------------------------------------------------------------------------------------------------
# Updates and pushing
# --------------------------------------------------------------------------------------------------

def "test updates multiple packages commits only tracked files and pushes" [] {
  let repo = (setup-repo)
  let actions = {
    pkg-a: {
      files: {
        "pkg-a.nix": "hash-a = \"sha256-new-a\";\n"
        "untracked.tmp": "ignore me\n"
      }
    }
    pkg-b: {
      files: {
        "pkg-b.nix": "hash-b = \"sha256-new-b\";\n"
      }
    }
  }

  let out = (
    run-nix-update $repo
      --packages "pkg-a\n  pkg-b"
      --extra-args "--build --commit=false"
      --actions $actions
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.calls [
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "--build" "--commit=false" "pkg-a"]
      has_gh_token: false
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "--build" "--commit=false" "pkg-b"]
      has_gh_token: false
    }
  ]

  let remote_log = (
    ^git -C $repo.remote log -1 "--format=%an|%ae|%s" $repo.branch
    | str trim
  )
  let expected_log = (
    $"($DEFAULT_BOT_NAME)|($DEFAULT_BOT_EMAIL)|chore\(nix\): update package hashes"
  )
  assert equal $remote_log $expected_log

  let committed_files = (
    ^git -C $repo.remote diff-tree --no-commit-id --name-only -r $repo.branch
    | lines
    | sort
  )
  assert equal $committed_files ["pkg-a.nix" "pkg-b.nix"]

  let untracked = (^git -C $repo.work ls-files --others --exclude-standard | lines)
  assert equal $untracked ["untracked.tmp"]

  let git_config = (open --raw ($repo.work | path join ".git/config"))
  assert (not ($git_config | str contains "extraheader"))
  assert (not ($git_config | str contains "ghs_test_token"))
}

def "test derives author identity from GitHub App slug" [] {
  let repo = (setup-repo)
  let actions = {
    default: {
      files: {
        "pkg-a.nix": "hash-a = \"sha256-app\";\n"
      }
    }
  }
  let gh = {
    "users/my-updater[bot]": {
      id: 12345678
      login: "my-updater[bot]"
    }
  }

  let out = (
    run-nix-update $repo
      --app-slug "my-updater"
      --commit-message "chore(nix): refresh hashes"
      --actions $actions
      --gh-responses $gh
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "default"]
      has_gh_token: false
    }
  ]

  let remote_log = (
    ^git -C $repo.remote log -1 "--format=%an|%ae|%s" $repo.branch
    | str trim
  )
  assert equal $remote_log (
    "my-updater[bot]|12345678+my-updater[bot]@users.noreply.github.com|chore(nix): refresh hashes"
  )
}

def "test exits cleanly without committing when nix-update makes no changes" [] {
  let repo = (setup-repo)
  let before_sha = (^git -C $repo.remote rev-parse $repo.branch | str trim)

  let out = (run-nix-update $repo --packages "default")

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert str contains $out.result.stdout "No tracked files changed"
  assert equal $out.calls [
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "default"]
      has_gh_token: false
    }
  ]

  let after_sha = (^git -C $repo.remote rev-parse $repo.branch | str trim)
  assert equal $after_sha $before_sha
}

# --------------------------------------------------------------------------------------------------
# Guards
# --------------------------------------------------------------------------------------------------

def "test skips when pull request author is not allowed" [] {
  let repo = (setup-repo)

  let out = (
    run-nix-update $repo
      --allowed-authors "renovate[bot] dependabot[bot]"
      --pr-author "contributor"
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert str contains $out.result.stdout "Skipping nix-update"
  assert equal $out.calls []
}

def "test skips when head commit author email already matches bot email" [] {
  let repo = (
    setup-repo
      --initial-author-name $DEFAULT_BOT_NAME
      --initial-author-email $DEFAULT_BOT_EMAIL
  )

  let out = (run-nix-update $repo --packages "default")

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert str contains $out.result.stdout "already matches bot email"
  assert equal $out.calls []
}

def "test fails fast when token or packages are missing" [] {
  let cases = [
    {
      name: "missing-token"
      gh_token: ""
      packages: "default"
      expected_err: "GH_TOKEN is required"
    }
    {
      name: "missing-packages"
      gh_token: "ghs_test_token"
      packages: "   \n  "
      expected_err: "PACKAGES must contain at least one flake package attribute"
    }
  ]

  for case in $cases {
    let repo = (setup-repo --case-dir $case.name)
    let out = (
      run-nix-update $repo
        --gh-token $case.gh_token
        --packages $case.packages
    )

    assert ($out.result.exit_code != 0) $case.name
    assert str contains $out.result.stderr $case.expected_err $case.name
    assert equal $out.calls [] $case.name
  }
}
