# ==================================================================================================
# Checks
# ==================================================================================================

{
  pkgs,
  dk,
  repo,
  packages,
  skillSource,
}:

let
  inherit (pkgs) lib;
in
{
  config-file = dk.nuTests { src = ./config-file; };
  pin-check = dk.nuTests { src = ./pin-check; };
  test-runner = dk.nuTests { src = ./test-runner; };

  actions = import ./actions { inherit pkgs dk repo; };
  dprint-markdown = import ./dprint-markdown { inherit pkgs dk; };
  node-tool = import ./node-tool { inherit pkgs dk; };
  rust-conventions = import ./rust-conventions { inherit pkgs dk; };
  skill-links = import ./skill-links { inherit pkgs skillSource; };
}
// lib.mapAttrs' (name: lib.nameValuePair "nu-tooling-${name}") (
  import ./nu-tooling { inherit pkgs dk; }
)
// lib.mapAttrs' (name: lib.nameValuePair "scripts-${name}") (
  import ./scripts { inherit pkgs dk packages; }
)
