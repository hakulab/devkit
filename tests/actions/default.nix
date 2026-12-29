# ==================================================================================================
# Action Checks
# ==================================================================================================

{
  pkgs,
  dk,
  repo,
}:

let
  inherit (pkgs) lib;

  mkAction =
    name:
    dk.writeNuApplication {
      inherit name;
      text = builtins.readFile (lib.path.append repo.root ".github/actions/${name}/${name}.nu");
    };

  mkSetupNixScript =
    name:
    pkgs.writeShellScriptBin name (
      builtins.readFile (lib.path.append repo.root ".github/actions/setup-nix/${name}.sh")
    );
in
dk.nuTests {
  src = ./.;
  runtimeInputs =
    map mkAction [
      "ci-result"
      "tagged-ci"
    ]
    ++ map mkSetupNixScript [
      "configure-private-access"
      "parse-private-repos"
    ];
}
