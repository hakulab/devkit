# ==================================================================================================
# Env File Helpers
# ==================================================================================================

def strip-quotes [value: string]: nothing -> string {
  if ($value | str length) < 2 {
    return $value
  }

  let double_quoted = ($value | str starts-with '"') and ($value | str ends-with '"')
  let single_quoted = ($value | str starts-with "'") and ($value | str ends-with "'")
  if $double_quoted or $single_quoted {
    $value | str substring 1..<-1
  } else {
    $value
  }
}

# Parse a literal `KEY=VALUE` env file into a record without `$VAR` expansion or inline `#`
# comments. Ignores blank lines and full-line `#` comments, strips matching outer single or
# double quotes, and raises an error on unreadable, empty, or malformed files.
export def load-env-file [file: path]: nothing -> record {
  let raw = try {
    open --raw $file
    | into string
  } catch {|err|
    error make {msg: $"Failed to read env file ($file): ($err.msg)"}
  }

  if ($raw | str trim | is-empty) {
    error make {msg: $"Env file ($file) is empty"}
  }

  $raw
  | lines
  | enumerate
  | reduce --fold {} {|entry, acc|
    let line = ($entry.item | str trim)
    if ($line | is-empty) or ($line | str starts-with "#") {
      $acc
    } else {
      let line_no = $entry.index + 1
      let parts = ($line | split row --number 2 "=")
      if ($parts | length) < 2 {
        error make {msg: $"Malformed env file ($file) at line ($line_no): missing '='"}
      }

      let key = ($parts.0 | str trim)
      if ($key | is-empty) {
        error make {msg: $"Malformed env file ($file) at line ($line_no): empty key"}
      }

      let value = (strip-quotes ($parts.1 | str trim))
      $acc | upsert $key $value
    }
  }
}
