# ==================================================================================================
# Test Runner Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use test-runner.testlib.nu [run-script run-script-or-bin]

def write-script [name: string, body: string]: nothing -> path {
  let path = $env.TMPDIR | path join $name
  $body | save --raw --force $path
  $path
}

def write-executable [dir: path, name: string, body: string]: nothing -> path {
  mkdir $dir
  let path = $dir | path join $name
  $"#!($nu.current-exe) --no-config-file\n($body)" | save --raw --force $path
  ^chmod +x $path
  $path
}

def "test run-script returns complete record for zero and nonzero exits" [] {
  let script = write-script "exit-code.nu" (
    '
    def main [code: int] {
      print "out"
      print -e "err"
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
      print -n $"got:($input)"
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

def "test run-script-or-bin runs fallback on PATH with args stdin and exit status" [] {
  let bin_dir = $env.TMPDIR | path join "bin"
  write-executable $bin_dir "fallback-bin" (
    '
    def --wrapped main [...args: string] {
      let input = ^cat | into binary | decode utf-8
      {
        args: $args
        stdin: $input
      }
      | to json --raw
      | print
      print -e "fallback stderr"
      exit 7
    }
    '
    | str dedent
  )
  let missing = $env.TMPDIR | path join "missing.nu"

  let result = with-env {PATH: ($env.PATH | prepend $bin_dir)} {
    "payload\n"
    | run-script-or-bin $missing "fallback-bin" pos1 --help --flag value
  }

  assert equal $result.exit_code 7
  assert equal $result.stderr "fallback stderr\n"
  assert equal ($result.stdout | from json) {
    args: ["pos1" "--help" "--flag" "value"]
    stdin: "payload\n"
  }
}

def "test run-script-or-bin runs existing script instead of fallback binary" [] {
  let script = write-script "real.nu" (
    '
    def main [] {
      print "from-script"
    }
    '
    | str dedent
  )
  let bin_dir = $env.TMPDIR | path join "bin"
  write-executable $bin_dir "fallback-bin" (
    '
    def main [] {
      print "from-fallback"
    }
    '
    | str dedent
  )

  let result = with-env {PATH: ($env.PATH | prepend $bin_dir)} {
    run-script-or-bin $script "fallback-bin"
  }

  assert equal $result {
    stdout: "from-script\n"
    stderr: ""
    exit_code: 0
  }
}

def "test run-script-or-bin fails through run-script when script is missing and bin is null" [] {
  let missing = $env.TMPDIR | path join "missing.nu"

  let result = run-script-or-bin $missing null

  assert ($result.exit_code != 0)
  assert ($result.stderr | is-not-empty)
}
