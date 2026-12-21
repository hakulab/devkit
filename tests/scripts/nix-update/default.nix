# ==================================================================================================
# Nix Update Check
# ==================================================================================================

{
  pkgs,
  dk,
  nix-update,
}:

dk.nuTests {
  src = ./.;
  runtimeInputs = [
    pkgs.git
    # Use the unwrapped script so `NU_TEST_STUBS` shadows `nix`, `nix-update`, and `gh` on `PATH`.
    nix-update.unwrapped
  ];
}
