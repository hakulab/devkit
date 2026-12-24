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
  esc = lib.escapeShellArg;

  # ------------------------------------------------------------------------------------------------
  # Locked tools
  # ------------------------------------------------------------------------------------------------
  nodeToolchain = {
    nodejs = pkgs.nodejs_26;
    pnpm = pkgs.pnpm_12;
  };

  nodeToolIn =
    dir: command:
    let
      runtimeInputs = builtins.attrValues nodeToolchain;
      dirArgs = lib.optionalString (dir != ".") " --dir ${esc dir}";
    in
    pkgs.writeShellApplication {
      name = command;
      text =
        if dir == "." then
          ''exec pnpm exec ${esc command} "$@"''
        else
          ''
            root=$(
              ${lib.getExe pkgs.git} rev-parse --show-toplevel 2>/dev/null || printf '%s' "$PWD"
            )
            dir=${esc dir}
            args=()
            for arg in "$@"; do
              if [[ "$arg" != -* && "$arg" != /* && -e "$arg" ]]; then
                args+=("$PWD/$arg")
              else
                args+=("$arg")
              fi
            done
            exec pnpm --dir "$root/$dir" exec ${esc command} "''${args[@]}"
          '';
      inherit runtimeInputs;
      passthru.prepare = pkgs.writeShellApplication {
        name = "pnpm-install";
        text = "exec pnpm${dirArgs} install --frozen-lockfile";
        inherit runtimeInputs;
      };
    };

  nodeTool = nodeToolIn ".";

  uvToolchain = {
    inherit uv;
  };

  uvTool =
    command:
    let
      runtimeInputs = builtins.attrValues uvToolchain;
    in
    pkgs.writeShellApplication {
      name = command;
      text = ''exec uv run --locked ${esc command} "$@"'';
      inherit runtimeInputs;
      passthru.prepare = pkgs.writeShellApplication {
        name = "uv-sync";
        text = "exec uv sync --locked";
        inherit runtimeInputs;
      };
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
    nodeToolIn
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
