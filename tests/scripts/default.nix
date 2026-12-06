# ==================================================================================================
# Script Checks
# ==================================================================================================

{
  dk,
  packages,
}:
{
  cachix-pin = import ./cachix-pin {
    inherit dk;
    inherit (packages) cachix-pin;
  };
  workers = import ./workers {
    inherit dk;
    inherit (packages) workers;
  };
}
