#!/usr/bin/env nu

# ==================================================================================================
# Cloudflare Workers
# ==================================================================================================

use std-rfc/str

def run-pnpm [commands: list<list<string>>] {
  if ($env.CLOUDFLARE_API_TOKEN? | is-empty) {
    error make {msg: "Set CLOUDFLARE_API_TOKEN on the Workers step"}
  }

  let shell = if ($env.WORKER_DEV_SHELL? | is-not-empty) {
    [$".#($env.WORKER_DEV_SHELL)"]
  } else {
    []
  }
  let steps = if ($env.WORKER_INSTALL? | default "") == "true" {
    [["install" "--frozen-lockfile"] ...$commands]
  } else {
    $commands
  }

  hide-env GH_TOKEN

  if ($steps | length) == 1 {
    (
      ^nix develop ...$shell
        --print-build-logs
        -c pnpm
          --dir $env.WORKER_DIRECTORY
          ...$steps.0
    )
  } else {
    let runner = (
      "
      let steps = $env.WORKER_PNPM_STEPS | from json
      hide-env WORKER_PNPM_STEPS
      for step in $steps {
        ^pnpm --dir $env.WORKER_DIRECTORY ...$step
      }
      "
      | str dedent
    )

    with-env {WORKER_PNPM_STEPS: ($steps | to json --raw)} {
      (
        ^nix develop ...$shell
          --print-build-logs
          -c $nu.current-exe
            --no-config-file
            --commands $runner
      )
    }
  }
}

def deploy [] {
  # An explicit empty environment selects the top-level config even with CLOUDFLARE_ENV set.
  let environment = $"--env=($env.WRANGLER_ENVIRONMENT)"
  let migrations = if $env.D1_DATABASE != "" {
    [["exec" "wrangler" "d1" "migrations" "apply" $env.D1_DATABASE "--remote" $environment]]
  } else {
    []
  }

  run-pnpm [
    ...$migrations
    ["run" "deploy" $environment]
  ]
}

def preview [number: int, sha: string, cleanup: bool] {
  let name = $"pr-($number)"
  let output = (mktemp --tmpdir-path $env.RUNNER_TEMP)

  let outcome = try {
    with-env {WRANGLER_OUTPUT_FILE_PATH: $output} {
      if $cleanup {
        let result = (
          run-pnpm [
            ["exec" "wrangler" "preview" "delete" "--name" $name "--skip-confirmation"]
          ]
          | complete
        )
        print --no-newline $result.stdout
        print --stderr --no-newline $result.stderr

        if $result.exit_code == 0 {
          0
        } else {
          # Cloudflare API error 10025 means the preview is already absent.
          let failures = (
            open --raw $output
            | from json --objects
            | where type == "command-failed"
          )

          if ($failures | get -o code) == [10025] {
            0
          } else {
            $result.exit_code
          }
        }
      } else {
        run-pnpm [
          ["exec" "wrangler" "preview" "--name" $name "--message" $"PR #($number) @ ($sha)"]
        ]

        open --raw $output
        | from json --objects
        | where type == "preview"
        | last
      }
    }
  } catch {|err|
    rm --force $output
    error make $err.raw
  }
  rm --force $output

  if $cleanup {
    if $outcome != 0 {
      exit $outcome
    }
    return {}
  }

  let preview_url = $outcome.preview_urls.0
  let deployment_url = $outcome.deployment_urls.0
  if (
    [$preview_url $deployment_url]
    | any {|url| $url !~ '^https://\S+$'}
  ) {
    error make {msg: "Wrangler returned an invalid preview or deployment URL"}
  }

  let deploy_time = (
    date now
    | date to-timezone utc
    | format date "%Y-%m-%d %H:%M UTC"
  )

  {
    preview-url: $preview_url
    deployment-url: $deployment_url
    short-sha: ($sha | str substring 0..<7)
    deploy-time: $deploy_time
  }
}

# Run after checkout and any artifact download.
def main [] {
  if (^git rev-parse HEAD | str trim) != $env.GITHUB_SHA {
    error make {msg: "Check out the event commit before running the Workers action"}
  }

  let outputs = match $env.GITHUB_EVENT_NAME {
    "push" | "workflow_dispatch" if ($env.GITHUB_REF | str starts-with "refs/heads/") => {
      let ref = (
        $env.GITHUB_REF
        | str replace "refs/" ""
        | url encode
      )
      let head = (
        ^gh api $"repos/($env.GITHUB_REPOSITORY)/git/ref/($ref)"
        | from json
      ).object.sha

      if $head != $env.GITHUB_SHA {
        print $"::notice::Skipping deploy because the branch moved on to ($head)"
        return
      }

      deploy
      {}
    }

    "pull_request" => {
      let event = open $env.GITHUB_EVENT_PATH
      let cleanup = $event.action == "closed"

      let pr = $event.pull_request
      if (
        $pr.head.repo.full_name? != $env.GITHUB_REPOSITORY
        or $pr.user.login == "dependabot[bot]"
      ) {
        return
      }

      let live = (
        ^gh api $"repos/($env.GITHUB_REPOSITORY)/pulls/($event.number)"
        | from json
      )
      let current = if $cleanup {
        $live.state == "closed"
      } else {
        (
          $live.state == "open"
          and $live.head.sha == $pr.head.sha
        )
      }

      if not $current {
        print "::notice::Skipping Workers preview operation because the pull request changed"
        return
      }

      preview $event.number $pr.head.sha $cleanup
    }

    _ => {
      error make {msg: "Expected a branch deployment or pull request event"}
    }
  }

  $outputs
  | insert applied true
  | transpose name value
  | each {|output| $"($output.name)=($output.value)\n"}
  | str join
  | save --append $env.GITHUB_OUTPUT
}
