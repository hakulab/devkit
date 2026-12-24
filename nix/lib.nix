# ==================================================================================================
# Package-bound Library
# ==================================================================================================

{
  pkgs,
  repo,
  git-hooks-nix,
  nushell,
  ruff,
  uv,
}:

let
  inherit (pkgs) lib;

  # ------------------------------------------------------------------------------------------------
  # Locked tools
  # ------------------------------------------------------------------------------------------------
  lockedTool =
    runtimeInputs: runner: prepare: command:
    pkgs.writeShellApplication {
      name = command;
      text = "exec ${runner} ${command} \"$@\"";
      inherit runtimeInputs;
      passthru.prepare = pkgs.writeShellApplication (prepare // { inherit runtimeInputs; });
    };

  nodeToolchain = {
    nodejs = pkgs.nodejs_26;
    pnpm = pkgs.pnpm_12;
  };

  nodeTool = lockedTool (builtins.attrValues nodeToolchain) "pnpm exec" {
    name = "pnpm-install";
    text = "exec pnpm install --frozen-lockfile";
  };

  uvToolchain = {
    inherit uv;
  };

  uvTool = lockedTool (builtins.attrValues uvToolchain) "uv run --locked" {
    name = "uv-sync";
    text = "exec uv sync --locked";
  };

  # ------------------------------------------------------------------------------------------------
  # Nushell tools
  # ------------------------------------------------------------------------------------------------
  mkNuApplication = import ./mk-nu-application.nix { inherit pkgs nushell; };
  writeNuApplication = import ./write-nu-application.nix { inherit pkgs nushell; };

  nuLib = lib.fileset.toSource {
    root = repo.lib;
    fileset = repo.lib;
  };

  nu-check = writeNuApplication {
    name = "nu-check";
    text = builtins.readFile (lib.path.append repo.src "nu-check.nu");
  };

  nu-test = writeNuApplication {
    name = "nu-test";
    text = builtins.readFile (lib.path.append repo.src "nu-test.nu");
    makeWrapperArgs = [
      "--suffix"
      "NU_LIB_DIRS"
      ":"
      "${nuLib}"
    ];
  };

  nuTests = import ./nu-test-check.nix { inherit pkgs nushell nu-test; };

  # ------------------------------------------------------------------------------------------------
  # Markdown tooling
  # ------------------------------------------------------------------------------------------------
  inherit (pkgs) dprint;
  dprintConfig = import ./dprint-config.nix { inherit pkgs repo; };
  markdownlintConfig = lib.path.append repo.root ".markdownlint.json";

  # ------------------------------------------------------------------------------------------------
  # Pre-commit hooks
  # ------------------------------------------------------------------------------------------------
  preCommit = import ./hooks {
    inherit
      pkgs
      repo
      git-hooks-nix
      dprint
      dprintConfig
      nodeTool
      nu-check
      ruff
      uvTool
      ;
  };
in
{
  inherit
    dprint
    dprintConfig
    markdownlintConfig
    mkNuApplication
    nodeTool
    nodeToolchain
    nu-check
    nu-test
    nuLib
    nuTests
    nushell
    preCommit
    uvTool
    uvToolchain
    writeNuApplication
    ;
}
