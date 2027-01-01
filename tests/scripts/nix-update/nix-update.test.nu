# ==================================================================================================
# nix-update Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../../scripts/nix-update.nu"

# --------------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------------

def --wrapped run-git [...args: string] {
  let result = (
    with-env {
      GIT_CONFIG_GLOBAL: "/dev/null"
      GIT_CONFIG_NOSYSTEM: "1"
    } {
      ^git ...$args | complete
    }
  )
  assert equal $result.exit_code 0 $"git ($args | str join ' ') failed: ($result.stderr)"
}

def setup-repo [
  --branch: string = "renovate/deps"
  --initial-author-name: string = "Renovate Bot"
  --initial-author-email: string = "29139614+renovate[bot]@users.noreply.github.com"
] {
  let root = (mktemp -d)
  let remote = ($root | path join "remote.git")
  let work = ($root | path join "work")
  mkdir $remote $work

  run-git init --bare --initial-branch=main $remote
  run-git init --initial-branch=main $work
  run-git -C $work remote add origin $remote

  let flake_nix = (
    '
    {
      inputs.devkit.url = "github:example/devkit/v11";
    }
    '
    | str dedent
  )
  let flake_lock = (
    {
      nodes: {}
      root: "root"
      version: 7
    }
    | to json
  )
  $flake_nix | save --force ($work | path join "flake.nix")
  $flake_lock | save --force ($work | path join "flake.lock")
  'hash-a = "sha256-old-a";' | save --force ($work | path join "pkg-a.nix")
  'hash-b = "sha256-old-b";' | save --force ($work | path join "pkg-b.nix")

  with-env {
    GIT_AUTHOR_NAME: $initial_author_name
    GIT_AUTHOR_EMAIL: $initial_author_email
    GIT_COMMITTER_NAME: $initial_author_name
    GIT_COMMITTER_EMAIL: $initial_author_email
  } {
    run-git -C $work add flake.nix flake.lock pkg-a.nix pkg-b.nix
    run-git -C $work commit -m "chore(deps): update lockfile"
  }

  run-git -C $work checkout -b $branch
  run-git -C $work push -u origin $branch

  {
    root: $root
    remote: $remote
    work: $work
    branch: $branch
  }
}

def run-nix-update [
  repo: record
  --packages: string = ""
  --app-slug: string = "my-updater"
  --nix-files: record = {}
  --actions: record = {}
  --gh-responses: record = {
    "users/my-updater[bot]": {
      id: 12345678
      login: "my-updater[bot]"
    }
  }
] {
  let log = ($repo.root | path join "calls.jsonl")
  rm -f $log

  let script_bin = if ($SCRIPT | path exists) {
    null
  } else {
    which nix-update | get 0.path
  }
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)

  let result = (
    with-env {
      PATH: $path
      GIT_CONFIG_GLOBAL: "/dev/null"
      GIT_CONFIG_NOSYSTEM: "1"
      NIX_UPDATE_TEST_LOG: $log
      NIX_UPDATE_TEST_NIX_FILES: ($nix_files | to json --raw)
      NIX_UPDATE_TEST_ACTIONS: ($actions | to json --raw)
      NIX_UPDATE_TEST_GH_RESPONSES: ($gh_responses | to json --raw)
      GITHUB_ACTIONS: "true"
      PACKAGES: $packages
      APP_SLUG: $app_slug
      HEAD_REF: $repo.branch
      GH_TOKEN: "ghs_test_token"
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

def "test refreshes flake.lock commits only tracked files and pushes" [] {
  let repo = (setup-repo)
  let updated_lock = (
    {
      nodes: {devkit: {}}
      root: "root"
      version: 7
    }
    | to json
  )
  let nix_files = {
    "flake.lock": $updated_lock
    "untracked.tmp": "ignore me"
  }

  let out = (run-nix-update $repo --nix-files $nix_files)

  assert equal $out.result.exit_code 0 $out.result.stderr
  let expected_mask = $"::add-mask::(("x-access-token:ghs_test_token" | encode base64))"
  assert ($expected_mask in ($out.result.stdout | lines))
  assert equal $out.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["flake" "lock"]
      has_gh_token: false
    }
  ]

  let remote_log = (
    ^git -C $repo.remote log -1 "--format=%an|%ae|%s" $repo.branch
    | str trim
  )
  let expected_log = "my-updater[bot]|12345678+my-updater[bot]@users.noreply.github.com|chore(nix): update flake.lock"
  assert equal $remote_log $expected_log

  let committed_files = (
    ^git -C $repo.remote diff-tree --no-commit-id --name-only -r $repo.branch
    | lines
    | sort
  )
  assert equal $committed_files ["flake.lock"]

  let untracked = (^git -C $repo.work ls-files --others --exclude-standard | lines)
  assert equal $untracked ["untracked.tmp"]

  let git_config = (open --raw ($repo.work | path join ".git/config"))
  assert (not ($git_config | str contains "extraheader"))
  assert (not ($git_config | str contains "ghs_test_token"))
}

def "test refreshes flake.lock and packages with GitHub App author" [] {
  let repo = (setup-repo)
  let updated_lock = (
    {
      nodes: {devkit: {}}
      root: "root"
      version: 7
    }
    | to json
  )
  let nix_files = {
    "flake.lock": $updated_lock
  }
  let packages = (
    "
    pkg-a
      pkg-b
    "
    | str dedent
  )
  let actions = {
    pkg-a: {
      files: {
        "pkg-a.nix": 'hash-a = "sha256-new-a";'
      }
    }
    pkg-b: {
      files: {
        "pkg-b.nix": 'hash-b = "sha256-new-b";'
      }
    }
  }

  let out = (
    run-nix-update $repo
      --packages $packages
      --nix-files $nix_files
      --actions $actions
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["flake" "lock"]
      has_gh_token: false
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "pkg-a"]
      has_gh_token: false
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "pkg-b"]
      has_gh_token: false
    }
  ]

  let remote_log = (
    ^git -C $repo.remote log -1 "--format=%an|%ae|%s" $repo.branch
    | str trim
  )
  let expected_log = "my-updater[bot]|12345678+my-updater[bot]@users.noreply.github.com|chore(nix): update flake.lock and package hashes"
  assert equal $remote_log $expected_log

  let committed_files = (
    ^git -C $repo.remote diff-tree --no-commit-id --name-only -r $repo.branch
    | lines
    | sort
  )
  assert equal $committed_files ["flake.lock" "pkg-a.nix" "pkg-b.nix"]
}

def "test uses package hashes commit message when flake.lock is unchanged" [] {
  let repo = (setup-repo)
  let actions = {
    default: {
      files: {
        "pkg-a.nix": 'hash-a = "sha256-new-a";'
      }
    }
  }

  let out = (
    run-nix-update $repo
      --packages "default"
      --actions $actions
  )

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert equal $out.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["flake" "lock"]
      has_gh_token: false
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "default"]
      has_gh_token: false
    }
  ]

  let remote_subject = (^git -C $repo.remote log -1 "--format=%s" $repo.branch | str trim)
  assert equal $remote_subject "chore(nix): update package hashes"
}

def "test exits cleanly without committing when nothing changed" [] {
  let repo = (setup-repo)
  let before_sha = (^git -C $repo.remote rev-parse $repo.branch | str trim)

  let out = (run-nix-update $repo --packages "default")

  assert equal $out.result.exit_code 0 $out.result.stderr
  assert str contains $out.result.stdout "No tracked files changed after Nix update"
  assert equal $out.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
    {
      tool: "nix"
      args: ["flake" "lock"]
      has_gh_token: false
    }
    {
      tool: "nix-update"
      args: ["--flake" "--version=skip" "default"]
      has_gh_token: false
    }
  ]

  let after_sha = (^git -C $repo.remote rev-parse $repo.branch | str trim)
  assert equal $after_sha $before_sha

  run-git -C $repo.work rm -q flake.nix
  (
    run-git
      -C $repo.work
      -c user.name="Renovate Bot"
      -c user.email="29139614+renovate[bot]@users.noreply.github.com"
      commit -m "chore: remove flake.nix"
  )
  let no_flake = (run-nix-update $repo)

  assert equal $no_flake.result.exit_code 0 $no_flake.result.stderr
  assert equal $no_flake.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
  ]
}

# --------------------------------------------------------------------------------------------------
# Guards
# --------------------------------------------------------------------------------------------------

def "test skips bot-authored heads" [] {
  let bot_repo = (
    setup-repo
      --initial-author-name "my-updater[bot]"
      --initial-author-email "12345678+my-updater[bot]@users.noreply.github.com"
  )

  let bot_head = (run-nix-update $bot_repo --packages "default")

  assert equal $bot_head.result.exit_code 0 $bot_head.result.stderr
  assert str contains $bot_head.result.stdout "already matches bot email"
  assert equal $bot_head.calls [
    {
      tool: "gh"
      args: ["api" "users/my-updater[bot]"]
      has_gh_token: true
    }
  ]
}
