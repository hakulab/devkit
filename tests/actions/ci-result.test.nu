# ==================================================================================================
# CI Result Tests
# ==================================================================================================

use std/assert
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "../../.github/actions/ci-result/ci-result.nu"

def job [
  id: int
  name: string
  conclusion: string
  --attempt: int = 1
]: nothing -> record {
  {
    id: $id
    name: $name
    run_attempt: $attempt
    status: "completed"
    conclusion: $conclusion
  }
}

def gate [
  name: string = "CI Result"
  --attempt: int = 1
]: nothing -> record {
  {
    id: 100
    name: $name
    run_attempt: $attempt
    status: "in_progress"
    conclusion: null
  }
}

def run-ci-result [
  pages: list<record>
  --gate-id: string = "100"
] {
  let responses_dir = ($env.TMPDIR | path join "responses")
  mkdir $responses_dir
  {
    exit_code: 0
    stdout: ($pages | to json)
    stderr: ""
  }
  | to json
  | save ($responses_dir | path join "default.json")

  let log = ($env.TMPDIR | path join "gh.jsonl")
  let path = ($env.PATH | prepend $env.NU_TEST_STUBS)

  let result = (
    with-env {
      PATH: $path
      STUB_GH_LOG: $log
      STUB_GH_RESPONSES_DIR: $responses_dir
      GITHUB_REPOSITORY: "hakulab/example"
      GITHUB_RUN_ID: "42"
      GATE_ID: $gate_id
    } {
      if ($SCRIPT | path exists) {
        run-script $SCRIPT
      } else {
        ^ci-result | complete
      }
    }
  )
  let calls = if ($log | path exists) {
    open --raw $log
    | lines
    | each {|line| $line | from json }
  } else {
    []
  }

  {
    result: $result
    calls: $calls
  }
}

def "test passes when all completed jobs succeeded or were skipped" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "Nix Check (ubuntu-latest)" "success")
          (job 2 "macOS Check" "skipped")
          (gate)
        ]
      }
    ]
  )

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
  assert equal $out.calls [
    [
      "api"
      "repos/hakulab/example/actions/runs/42/jobs"
      "--method"
      "GET"
      "--raw-field"
      "filter=all"
      "--raw-field"
      "per_page=100"
      "--paginate"
      "--slurp"
    ]
  ]
}

def "test fails with error annotations for failed or cancelled jobs" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "Build" "failure")
          (job 2 "Matrix (macos)" "cancelled")
          (gate)
        ]
      }
    ]
  )

  assert equal $out.result.exit_code 1
  assert equal $out.result.stderr ""
  assert equal ($out.result.stdout | lines | sort) [
    "::error::Build: failure"
    "::error::Matrix (macos): cancelled"
  ]
}

def "test uses the latest run attempt per job name across pages" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "Build" "failure")
          (gate --attempt 2)
        ]
      }
      {
        jobs: [
          (job 2 "Build" "success" --attempt 2)
        ]
      }
    ]
  )

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
}

def "test ignores jobs outside the gate workflow prefix" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "other / Lint" "failure")
          (job 2 "sub / Test" "success")
          (gate "sub / CI Result")
        ]
      }
    ]
  )

  assert equal $out.result {
    exit_code: 0
    stdout: ""
    stderr: ""
  }
}

def "test fails when a job with the gate workflow prefix failed" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "other / Lint" "failure")
          (job 2 "sub / Test" "failure")
          (gate "sub / CI Result")
        ]
      }
    ]
  )

  assert equal $out.result {
    exit_code: 1
    stdout: "::error::sub / Test: failure\n"
    stderr: ""
  }
}

def "test errors when the gate job is missing from the workflow run" [] {
  let out = (
    run-ci-result [
      {
        jobs: [
          (job 1 "Build" "success")
        ]
      }
    ] --gate-id "999"
  )

  assert equal $out.result {
    exit_code: 1
    stdout: ""
    stderr: "job 999 is missing from this workflow run\n"
  }
}
