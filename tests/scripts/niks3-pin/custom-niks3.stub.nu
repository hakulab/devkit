#!/usr/bin/env nu

# ==================================================================================================
# custom-niks3 Stub
# ==================================================================================================

def --wrapped main [...args: string] {
  with-env {NIKS3_STUB_NAME: "custom-niks3"} {
    ^($env.NU_TEST_STUBS | path join "niks3") ...$args
  }
}
