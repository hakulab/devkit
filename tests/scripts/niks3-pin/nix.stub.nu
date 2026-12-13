#!/usr/bin/env nu

# ==================================================================================================
# nix Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  let token_files = (glob ($env.TMPDIR | path join "niks3-auth-token.*"))
  let entry = {
    cmd: "nix"
    args: $args
    token_files_present: $token_files
  }
  $"($entry | to json --raw)\n" | save --append $env.NIKS3_PIN_TEST_LOG

  let installable = ($args.1 | str replace --regex '^\.#' "" | str replace --all "." "-")
  if ($env.NIKS3_PIN_MULTI_OUTPUT? | default "") == "1" {
    print $"/nix/store/stub-($installable)-out"
    print $"/nix/store/stub-($installable)-dev"
    return
  }

  print $"/nix/store/stub-($installable)"
}
