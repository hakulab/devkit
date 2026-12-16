# ==================================================================================================
# Rust Conventions Hook Tests
# ==================================================================================================

use std/assert

const FIXTURES = path self "fixtures"

def run-hook [name: string, extra_files: record = {}] {
  let work = ($env.TMPDIR | path join $name)
  let home = ($env.TMPDIR | path join "home")
  let src = ($work | path join "src")
  mkdir $src $home

  (
    ^git
      -C $work
    init
      -q
  )
  ^cp ($FIXTURES | path join $"($name).rs") ($src | path join $"($name).rs")
  for entry in ($extra_files | transpose name content) {
    $entry.content | save ($src | path join $entry.name)
  }
  ^git -C $work add "src"

  with-env {HOME: $home} {
    cd $work
    ^run-hooks rust-conventions | complete
  }
}

def assert-rule [name: string, expected: int] {
  let result = (run-hook $name)
  let output = $"($result.stdout)\n($result.stderr)"
  assert not equal $result.exit_code 0 $output

  let error_lines = ($output | lines | where { $in =~ '^\s*error\[' })
  let expected_prefix = $"error[rust-($name)]:"
  let matched = ($error_lines | where { $in | str contains $expected_prefix })
  assert equal ($error_lines | length) $expected $output
  assert equal ($matched | length) $expected $output
}

def "test accepts valid Rust and ignores non-Rust files" [] {
  let extra = {
    "notes.txt": "fn ignored() { use std::io; }\n"
  }
  let result = (run-hook "valid" $extra)
  let output = $"($result.stdout)\n($result.stderr)"
  assert equal $result.exit_code 0 $output
}

def "test flags function-scoped-use" [] {
  assert-rule "function-scoped-use" 6
}

def "test flags indoc-closing-layout" [] {
  assert-rule "indoc-closing-layout" 9
}

def "test flags indoc-qualified-macro" [] {
  assert-rule "indoc-qualified-macro" 4
}

def "test flags indoc-trim-newline" [] {
  assert-rule "indoc-trim-newline" 6
}

def "test flags let-underscore" [] {
  assert-rule "let-underscore" 3
}
