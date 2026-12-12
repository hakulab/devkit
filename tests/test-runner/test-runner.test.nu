# ==================================================================================================
# Test Runner Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use test-runner.testlib.nu [run-script]

def write-script [name: string, body: string]: nothing -> path {
  let path = $env.TMPDIR | path join $name
  $body | save --raw --force $path
  $path
}

def "test run-script returns complete record for zero and nonzero exits" [] {
  let script = write-script "exit-code.nu" (
    '
    def main [code: int] {
      print "out"
      print --stderr "err"
      exit $code
    }
    '
    | str dedent
  )
  let cases = [
    [name code];
    ["zero exit" 0]
    ["nonzero exit" 3]
  ]

  for case in $cases {
    let result = run-script $script ($case.code | into string)

    assert equal $result {
      stdout: "out\n"
      stderr: "err\n"
      exit_code: $case.code
    } $case.name
  }
}

def "test run-script forwards positional arguments and flags" [] {
  let script = write-script "args.nu" (
    "
    def --wrapped main [...args: string] {
      $args | to json --raw | print
    }
    "
    | str dedent
  )

  let result = run-script $script pos1 --help --flag value -f

  assert equal $result.exit_code 0
  assert equal $result.stderr ""
  assert equal ($result.stdout | from json) ["pos1" "--help" "--flag" "value" "-f"]
}

def "test run-script forwards stdin to the child script" [] {
  let script = write-script "stdin.nu" (
    '
    def main [] {
      let input = ^cat | into binary | decode utf-8
      print --no-newline $"got:($input)"
    }
    '
    | str dedent
  )

  let result = "line one\nline two\n" | run-script $script

  assert equal $result {
    stdout: "got:line one\nline two\n"
    stderr: ""
    exit_code: 0
  }
}

def "test run-script propagates library directories as a list and as a joined string" [] {
  let lib_dir = $env.TMPDIR | path join "lib"
  let extra_dir = $env.TMPDIR | path join "extra"
  mkdir $lib_dir $extra_dir
  (
    '
    export def greet [name: string]: nothing -> string {
      $"hello ($name)"
    }
    '
    | str dedent
  )
  | save --raw ($lib_dir | path join "custom.nu")
  let script = write-script "uses-lib.nu" (
    "
    use custom.nu [greet]
    def main [label: string] {
      print (greet $label)
    }
    "
    | str dedent
  )
  let cases = [
    [name lib_dirs label];
    ["list" [$lib_dir] "list"]
    ["joined string" ([$extra_dir $lib_dir] | str join (char esep)) "string"]
  ]

  for case in $cases {
    let result = with-env {NU_LIB_DIRS: $case.lib_dirs} {
      run-script $script $case.label
    }

    assert equal $result {
      stdout: $"hello ($case.label)\n"
      stderr: ""
      exit_code: 0
    } $case.name
  }
}

def "test run-script runs standalone scripts when library directories are empty or unset" [] {
  let script = write-script "standalone.nu" (
    '
    def main [] {
      print "standalone"
    }
    '
    | str dedent
  )

  let empty_list = with-env {NU_LIB_DIRS: []} {
    run-script $script
  }
  let empty_string = with-env {NU_LIB_DIRS: ""} {
    run-script $script
  }
  let unset = do {
    hide-env -i NU_LIB_DIRS
    run-script $script
  }

  let expected = {
    stdout: "standalone\n"
    stderr: ""
    exit_code: 0
  }
  assert equal $empty_list $expected "empty list"
  assert equal $empty_string $expected "empty string"
  assert equal $unset $expected "unset"
}
