# ==================================================================================================
# Rust Conventions Hook Check
# ==================================================================================================

{
  pkgs,
  dk,
}:

let
  preCommit = dk.preCommit {
    src = ./.;
    hooks.rust-conventions.enable = true;
  };
in
dk.nuTests {
  src = ./.;
  runtimeInputs = [ pkgs.git ] ++ preCommit.nativeBuildInputs;
}
