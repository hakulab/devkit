# ==================================================================================================
# Node Tool Check
# ==================================================================================================

{
  pkgs,
  dk,
}:

let
  rootEslint = dk.nodeTool "eslint";
  webEslint = dk.nodeToolIn "web" "eslint";
  webTsc = dk.nodeToolIn "web" "tsc";
  spacedEslint = dk.nodeToolIn "my web" "eslint";
in
pkgs.runCommand "node-tool"
  {
    GIT = pkgs.lib.getExe pkgs.git;
    ROOT_ESLINT = "${rootEslint}/bin/eslint";
    ROOT_PREPARE = "${rootEslint.passthru.prepare}/bin/pnpm-install";
    WEB_ESLINT = "${webEslint}/bin/eslint";
    WEB_PREPARE = "${webEslint.passthru.prepare}/bin/pnpm-install";
    WEB_TSC_PREPARE = "${webTsc.passthru.prepare}/bin/pnpm-install";
    SPACED_ESLINT = "${spacedEslint}/bin/eslint";
    SPACED_PREPARE = "${spacedEslint.passthru.prepare}/bin/pnpm-install";
    STUB = ./eslint-stub.sh;
  }
  ''
    bash ${./test.sh}
    touch "$out"
  ''
