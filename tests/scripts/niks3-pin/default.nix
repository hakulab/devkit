# ==================================================================================================
# niks3 Pin Check
# ==================================================================================================

{
  dk,
  niks3-pin,
}:

dk.nuTests {
  src = ./.;
  runtimeInputs = [
    # Use the unwrapped script so `NU_TEST_STUBS` can shadow `niks3` on `PATH`.
    niks3-pin.unwrapped
  ];
}
