# ==================================================================================================
# Workers Check
# ==================================================================================================

{
  dk,
  workers,
}:

dk.nuTests {
  src = ./.;
  runtimeInputs = [
    # Use the unwrapped script so `NU_TEST_STUBS` can shadow `gh` and `git` on `PATH`.
    workers.unwrapped
  ];
}
