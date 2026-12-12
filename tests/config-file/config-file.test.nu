# ==================================================================================================
# Config File Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use config-file.nu [open-record save-atomic]

def make-stub [bin_dir: path, name: string, body: string] {
  mkdir $bin_dir
  let stub = $bin_dir | path join $name
  $"#!($nu.current-exe) --no-config-file\n($body)" | save --raw --force $stub
  ^chmod 755 $stub
}

def "test open-record reads a record" [] {
  let expected = {
    name: "demo"
    count: 2
  }
  let path = $env.TMPDIR | path join "sample.json"
  $expected | to json | save --raw $path

  let actual = open-record $path

  assert equal $actual $expected
}

def "test open-record falls back to an empty record" [] {
  let missing = $env.TMPDIR | path join "missing.json"
  let empty = $env.TMPDIR | path join "empty.json"
  let list = $env.TMPDIR | path join "list.json"
  "" | save --raw $empty
  "[1, 2, 3]" | save --raw $list

  assert equal (open-record $missing) {} "missing"
  assert equal (open-record $empty) {} "empty"
  assert equal (open-record $list) {} "non-record"
}

def "test save-atomic creates a missing target with private mode" [] {
  let dir = $env.TMPDIR | path join "create"
  mkdir $dir
  let target = $dir | path join "config.json"

  save-atomic "hello\n" $target

  assert equal (open --raw $target) "hello\n"
  assert equal (ls --long $target | first | get mode) "rw-------"
  assert equal (ls --all $dir | get name | path basename) ["config.json"]
}

def "test save-atomic replaces an existing target without leftover temp files" [] {
  let dir = $env.TMPDIR | path join "replace"
  mkdir $dir
  let target = $dir | path join "config.json"
  "old\n" | save --raw $target

  save-atomic "new\n" $target

  assert equal (open --raw $target) "new\n"
  assert equal (ls --all $dir | get name | path basename) ["config.json"]
}

def "test save-atomic applies mode before publishing" [] {
  let dir = $env.TMPDIR | path join "mode"
  mkdir $dir
  let target = $dir | path join "config.json"

  save-atomic "public\n" $target --mode "0644"

  assert equal (open --raw $target) "public\n"
  assert equal (ls --long $target | first | get mode) "rw-r--r--"
  assert equal (ls --all $dir | get name | path basename) ["config.json"]
}

def "test save-atomic applies owner before publishing" [] {
  let dir = $env.TMPDIR | path join "owner"
  mkdir $dir
  let target = $dir | path join "config.json"
  let log = $env.TMPDIR | path join "chown.json"
  let bin_dir = $env.TMPDIR | path join "bin"
  make-stub $bin_dir "chown" (
    "
    def main [owner: string, path: path] {
      {
        owner: $owner
        path: $path
        target_existed: ($env.CHOWN_TARGET | path exists)
      }
      | to json
      | save --raw --force $env.CHOWN_LOG
    }
    "
    | str dedent
  )

  with-env {
    PATH: ($env.PATH | prepend $bin_dir)
    CHOWN_LOG: $log
    CHOWN_TARGET: $target
  } {
    save-atomic "owned\n" $target --owner "alice:staff"
  }

  let recorded = open $log
  assert equal $recorded.owner "alice:staff"
  assert equal ($recorded.path | path dirname) $dir
  assert ($recorded.path | path basename | str starts-with ".config.json.")
  assert (not $recorded.target_existed)
  assert equal (open --raw $target) "owned\n"
  assert equal (ls --all $dir | get name | path basename) ["config.json"]
}

def "test save-atomic cleans up temp file and preserves target when mv fails" [] {
  let dir = $env.TMPDIR | path join "mv-fail"
  mkdir $dir
  let target = $dir | path join "config.json"
  "original\n" | save --raw $target
  let bin_dir = $env.TMPDIR | path join "bin"
  make-stub $bin_dir "mv" (
    "
    def --wrapped main [..._args] {
      exit 1
    }
    "
    | str dedent
  )

  let failed = (
    with-env {PATH: ($env.PATH | prepend $bin_dir)} {
      try {
        save-atomic "replacement\n" $target
        false
      } catch {
        true
      }
    }
  )

  assert $failed
  assert equal (open --raw $target) "original\n"
  assert equal (ls --all $dir | get name | path basename) ["config.json"]
}
