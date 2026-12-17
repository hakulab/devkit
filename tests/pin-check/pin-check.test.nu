# ==================================================================================================
# Pin Check Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use test-runner.testlib.nu [run-script]

const SCRIPT = path self "audit.testlib.nu"

def "test list is offline and leaves row closures lazy" [] {
  let results = (
    with-env {
      PIN_CASE: "list"
      PATH: []
    } {
      [
        (run-script $SCRIPT list)
        (run-script $SCRIPT list --footer "See the project guide.")
      ]
    }
  )

  let listing = (
    "
    Manual pins tracked by this script:

    Packages
      sample

    "
    | str dedent
  )
  let listing_with_footer = (
    "
    Manual pins tracked by this script:

    Packages
      sample

    See the project guide.

    "
    | str dedent
  )
  assert equal $results [
    {
      stdout: $listing
      stderr: ""
      exit_code: 0
    }
    {
      stdout: $listing_with_footer
      stderr: ""
      exit_code: 0
    }
  ]
}

def "test check derives exit code from outcomes and diagnoses incomplete groups" [] {
  let cases = [
    {
      name: "current"
      code: 0
      summary: "0 stale, 0 unknown."
      label: "tracks channel 1.0 to 2.0"
      warnings: []
    }
    {
      name: "stale"
      code: 1
      summary: "1 stale, 0 unknown."
      label: "pin superseded"
      warnings: []
    }
    {
      name: "mixed"
      code: 2
      summary: "1 stale, 2 unknown."
      label: "UNKNOWN"
      warnings: ["cannot read missing version" "failed: upstream unavailable"]
    }
    {
      name: "blank"
      code: 2
      summary: "0 stale, 1 unknown."
      label: "UNKNOWN"
      warnings: ["sample: no value found"]
    }
    {
      name: "github"
      code: 2
      summary: "0 stale, 1 unknown."
      label: "UNKNOWN"
      warnings: ["sample: gh: Service unavailable (HTTP 503)"]
    }
    {
      name: "empty"
      code: 2
      summary: "0 stale, 1 unknown."
      label: "UNKNOWN"
      warnings: ["Packages: no pins matched"]
    }
  ]

  for case in $cases {
    let result = (with-env {
      PIN_CASE: $case.name
      PATH: [$env.NU_TEST_STUBS]
    } {
      run-script $SCRIPT
    })

    assert equal $result.exit_code $case.code $case.name
    assert ($result.stdout | str contains $case.summary) $case.name
    let table = ($result.stdout | split row $case.summary | first)
    assert ($table | str contains $case.label) $case.name
    assert (not ($table | str contains "outcome")) $case.name
    assert equal ($result.stderr | lines | sort) $case.warnings $case.name
  }
}

def "test check preserves group order across multiple groups including empty groups" [] {
  let result = (
    with-env {
      PIN_CASE: "multi-group"
      PATH: [$env.NU_TEST_STUBS]
    } {
      run-script $SCRIPT
    }
  )

  assert equal $result.exit_code 2
  assert equal ($result.stderr | lines) ["Empty: no pins matched"]
  assert ($result.stdout | str contains "1 stale, 1 unknown.")

  let before_summary = ($result.stdout | split row "1 stale, 1 unknown." | first)
  assert (not ($before_summary | str contains "outcome"))

  let parts = ($before_summary | split row "\nEmpty\n")
  assert equal ($parts | length) 2

  assert ($parts.0 | str contains "First")
  assert ($parts.0 | str contains "alpha")
  assert ($parts.0 | str contains "beta")
  assert (not ($parts.0 | str contains "gamma"))

  assert ($parts.1 | str contains "Last")
  assert ($parts.1 | str contains "gamma")
  assert (not ($parts.1 | str contains "alpha"))
  assert (not ($parts.1 | str contains "beta"))
}

def "test repo-root reports the expected checkout when Git fails" [] {
  let result = (with-env {PATH: [$env.NU_TEST_STUBS]} {
    run-script $SCRIPT root
  })

  assert equal $result {
    stdout: ""
    stderr: "error: cannot find the repository root. Run inside the example checkout.\n"
    exit_code: 2
  }
}
