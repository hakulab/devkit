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
  normalizeDirectory =
    dir:
    if !builtins.isString dir then
      throw "directory must be a repository-relative string path"
    else if lib.hasPrefix "/" dir then
      throw "directory must be relative to the repository root: ${dir}"
    else
      let
        parts = builtins.filter (part: part != "" && part != ".") (lib.splitString "/" dir);
      in
      if lib.elem ".." parts then
        throw "directory must not contain `..`: ${dir}"
      else if parts == [ ] then
        "."
      else
        lib.concatStringsSep "/" parts;

  normalizeToolSpec =
    spec:
    if builtins.isString spec then
      {
        command = spec;
        directory = ".";
      }
    else
      (
        {
          command,
          directory ? ".",
        }:
        {
          inherit command directory;
        }
      )
        spec;

  lockedTool =
    {
      runtimeInputs,
      program,
      directoryFlag,
      runArgs,
      prepareName,
      prepareArgs,
    }:
    spec:
    let
      parsed = normalizeToolSpec spec;
      command =
        if builtins.isString parsed.command && parsed.command != "" then
          parsed.command
        else
          throw "lockedTool: `command` must be a non-empty string";
      dir = normalizeDirectory parsed.directory;
      dirArgs = lib.optionals (dir != ".") [
        directoryFlag
        dir
      ];
      execArgs = args: lib.escapeShellArgs ([ program ] ++ dirArgs ++ args);
    in
    pkgs.writeShellApplication {
      name = command;
      text = "exec ${execArgs (runArgs ++ [ command ])} \"$@\"";
      inherit runtimeInputs;
      passthru.prepare = pkgs.writeShellApplication {
        name = prepareName;
        text = "exec ${execArgs prepareArgs}";
        inherit runtimeInputs;
      };
    };

  nodeToolchain = {
    nodejs = pkgs.nodejs_26;
    pnpm = pkgs.pnpm_12;
  };

  nodeTool = lockedTool {
    runtimeInputs = builtins.attrValues nodeToolchain;
    program = "pnpm";
    directoryFlag = "--dir";
    runArgs = [ "exec" ];
    prepareName = "pnpm-install";
    prepareArgs = [
      "install"
      "--frozen-lockfile"
    ];
  };

  uvToolchain = {
    inherit uv;
  };

  uvTool = lockedTool {
    runtimeInputs = builtins.attrValues uvToolchain;
    program = "uv";
    directoryFlag = "--directory";
    runArgs = [
      "run"
      "--locked"
    ];
    prepareName = "uv-sync";
    prepareArgs = [
      "sync"
      "--locked"
    ];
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
      normalizeDirectory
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
