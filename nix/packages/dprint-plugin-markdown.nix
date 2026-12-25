# ==================================================================================================
# Dprint Markdown Plugin
# ==================================================================================================

{
  pkgs,
  url,
}:

# Package the pinned WASM directly so it stays in sync with dprint.json across nixpkgs revisions,
# both older pins on 0.20.0 (which rewrote protected content) and newer buildRustPackage builds.
pkgs.stdenvNoCC.mkDerivation {
  pname = "dprint-plugin-markdown";
  version = "0.29.0";

  src = pkgs.fetchurl {
    inherit url;
    hash = "sha256-cUrqdVXdmDGGG+Rm2osmstkjFtPN5VDvPh9jsx9OowI=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm644 "$src" "$out/plugin.wasm"
    runHook postInstall
  '';

  meta = {
    description = "Markdown code formatter plugin for dprint";
    homepage = "https://github.com/dprint/dprint-plugin-markdown";
    license = pkgs.lib.licenses.mit;
    platforms = pkgs.lib.platforms.all;
  };
}
