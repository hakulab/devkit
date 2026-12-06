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
  # Docs shell
  # ------------------------------------------------------------------------------------------------
  mkDocsShell =
    {
      name ? "docs-website",
      extraPackages ? [ ],
    }:
    pkgs.mkShell {
      inherit name;
      packages =
        builtins.attrValues nodeToolchain
        ++ [
          pkgs.lychee
          pkgs.playwright-driver.browsers
        ]
        ++ extraPackages;
      env.PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers}";
      # Export in shellHook so outer mkShell inputsFrom compositions inherit the path.
      shellHook = ''
        export PLAYWRIGHT_BROWSERS_PATH=${pkgs.lib.escapeShellArg pkgs.playwright-driver.browsers}
      '';
    };

  # ------------------------------------------------------------------------------------------------
  # Nushell tools
  # ------------------------------------------------------------------------------------------------
  mkNuApplication = import ./mk-nu-application.nix { inherit pkgs nushell; };
  writeNuApplication = import ./write-nu-application.nix { inherit pkgs nushell; };

  writeNuBin =
    name: script:
    writeNuApplication {
      inherit name;
      text = builtins.readFile script;
    };

  nu-check = writeNuBin "nu-check" ../src/nu-check.nu;
  nu-test = writeNuBin "nu-test" ../src/nu-test.nu;

  nuTests = import ./nu-test-check.nix { inherit pkgs nushell nu-test; };

  # ------------------------------------------------------------------------------------------------
  # Markdown formatter
  # ------------------------------------------------------------------------------------------------
  inherit (pkgs) dprint;
  dprintConfig = import ./dprint-config.nix { inherit pkgs repo; };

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
    mkDocsShell
    mkNuApplication
    nodeTool
    nodeToolchain
    nu-check
    nu-test
    nuTests
    nushell
    preCommit
    uvTool
    uvToolchain
    writeNuApplication
    ;
}
