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
  actions = import ./actions { inherit pkgs dk repo; };
  config-file = dk.nuTests { src = ./config-file; };
  dprint-markdown = import ./dprint-markdown { inherit pkgs dk; };
  pin-check = dk.nuTests { src = ./pin-check; };
  skill-links = import ./skill-links { inherit pkgs skillSource; };
  test-runner = dk.nuTests { src = ./test-runner; };
}
// lib.mapAttrs' (name: lib.nameValuePair "nu-tooling-${name}") (
  import ./nu-tooling { inherit pkgs dk; }
)
// lib.mapAttrs' (name: lib.nameValuePair "scripts-${name}") (
  import ./scripts { inherit dk packages; }
)
