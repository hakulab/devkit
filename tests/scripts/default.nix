# ==================================================================================================
# Script Checks
# ==================================================================================================

{
  dk,
  packages,
}:
{
  niks3-pin = import ./niks3-pin {
    inherit dk;
    inherit (packages) niks3-pin;
  };
  workers = import ./workers {
    inherit dk;
    inherit (packages) workers;
  };
}
