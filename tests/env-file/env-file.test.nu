# ==================================================================================================
# Env File Tests
# ==================================================================================================

use std/assert
use std-rfc/str
use env-file.nu [load-env-file]

def "test load-env-file parses entries, quotes, comments, and duplicates" [] {
  let path = $env.TMPDIR | path join "sample.env"
  (
    r#'
    # Leading comment

    APP_NAME=demo
    EMPTY=
    URL=https://example.com?a=1&b=2
    DOUBLE = "  spaced # hash = eq  "
    SINGLE='  spaced # hash = eq  '
    LONE_QUOTE="
    HASH=value # kept
    DUP=first
    DUP=second
    '#
    | str dedent
  )
  | save --raw $path

  let actual = load-env-file $path

  assert equal $actual {
    APP_NAME: "demo"
    EMPTY: ""
    URL: "https://example.com?a=1&b=2"
    DOUBLE: "  spaced # hash = eq  "
    SINGLE: "  spaced # hash = eq  "
    LONE_QUOTE: '"'
    HASH: "value # kept"
    DUP: "second"
  }
}

def "test load-env-file returns empty record for comments-only file" [] {
  let path = $env.TMPDIR | path join "comments.env"
  (
    "
    # First comment

      # Indented comment
    "
    | str dedent
  )
  | save --raw $path

  let actual = load-env-file $path

  assert equal $actual {}
}

def "test load-env-file rejects missing, empty, and malformed files" [] {
  let cases = [
    [name content expected];
    ["missing file" null "Failed to read env file"]
    ["invalid utf8" 0x[ff fe 41 3d 42] "Failed to read env file"]
    ["empty file" "" "is empty"]
    ["whitespace only" "  \n\t\n" "is empty"]
    ["missing equals" "# comment\n\nKEY_ONLY\n" "line 3: missing '='"]
    ["empty key" "# comment\n=value\n" "line 2: empty key"]
  ]

  for case in $cases {
    let path = $env.TMPDIR | path join $"($case.name | str replace --all " " "-").env"
    if $case.content != null {
      $case.content | save --raw $path
    }

    let err = try {
      load-env-file $path
      null
    } catch {|e|
      $e.msg
    }

    assert ($err != null) $case.name
    assert str contains ($err | default "") $case.expected $case.name
  }
}
