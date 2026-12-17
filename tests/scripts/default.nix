# ==================================================================================================
# Script Checks
# ==================================================================================================

{
  pkgs,
  dk,
  packages,
}:
{
  niks3-pin = import ./niks3-pin {
    inherit dk;
    inherit (packages) niks3-pin;
  };
  nix-update = import ./nix-update {
    inherit pkgs dk;
    inherit (packages) nix-update;
  };
  workers = import ./workers {
    inherit dk;
    inherit (packages) workers;
  };
}
