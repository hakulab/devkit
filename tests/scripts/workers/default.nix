# ==================================================================================================
# Workers Check
# ==================================================================================================

{
  dk,
}:

let
  # Wrap without runtimeInputs so `NU_TEST_STUBS` can shadow `gh` and `git` on `PATH`
  # (`packages.workers` prepends them via `--prefix PATH`).
  workers = dk.writeNuApplication {
    name = "workers";
    text = builtins.readFile ../../../scripts/workers.nu;
  };
in
dk.nuTests {
  src = ./.;
  runtimeInputs = [
    workers
  ];
}
