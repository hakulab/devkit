# ==================================================================================================
# Baseline Hooks
# ==================================================================================================

{
  pkgs,
  repo,
  src,
  configEntry,
  directoryFiles,
  dprint,
  dprintConfig,
  nodeTool,
  normalizeDirectory,
  nu-check,
  nuCheckEntry,
  ruff,
  uvTool,
}:

let
  inherit (pkgs) lib;

  # ------------------------------------------------------------------------------------------------
  # Patched packages
  # ------------------------------------------------------------------------------------------------
  actionlint = pkgs.callPackage ../packages/actionlint.nix { };

  # ------------------------------------------------------------------------------------------------
  # Linter configuration
  # ------------------------------------------------------------------------------------------------
  markdownlintCli2Config = lib.fileset.toSource {
    inherit (repo) root;
    fileset = lib.fileset.unions [
      (lib.path.append repo.root ".markdownlint-cli2.jsonc")
      (lib.path.append repo.root ".markdownlint.json")
    ];
  };

  rustConventionsConfig = lib.fileset.toSource {
    root = ./rust-conventions;
    fileset = ./rust-conventions;
  };

  # ------------------------------------------------------------------------------------------------
  # Formatter configuration
  # ------------------------------------------------------------------------------------------------
  projectConfig =
    file: if builtins.pathExists "${src}/${file}" then file else "${lib.path.append repo.root file}";

  # ------------------------------------------------------------------------------------------------
  # Shared hook settings
  # ------------------------------------------------------------------------------------------------
  ruffHook = {
    require_serial = true;
    types = [ "file" ];
    types_or = [
      "python"
      "pyi"
      "jupyter"
    ];
  };

  # ------------------------------------------------------------------------------------------------
  # Definition priority
  # ------------------------------------------------------------------------------------------------
  # git-hooks.nix defines its hooks with `mkDefault`, so baseline values sit between those and a
  # consumer's definitions. `args` and `excludes` concatenate, with a consumer's list last.
  baselinePriority =
    path: value:
    if
      lib.elem (lib.last path) [
        "args"
        "excludes"
      ]
    then
      lib.mkBefore value
    else
      lib.mkOverride 900 value;
in
{ config, ... }:
{
  # Keep only conventional fixture and snapshot directories. Add project paths via `excludes`.
  excludes = [
    "(^|/)__fixtures__/"
    "(^|/)fixtures/"
    "(^|/)__snapshots__/"
    "(^|/)testdata/"
  ];

  hooks = lib.mapAttrsRecursiveCond (attrs: !lib.isDerivation attrs) baselinePriority {
    # ----------------------------------------------------------------------------------------------
    # General
    # ----------------------------------------------------------------------------------------------
    check-added-large-files.enable = true;
    check-merge-conflicts.enable = true;

    cspell = {
      enable = true;
      args = [
        "--no-progress"
        "--no-must-find-files"
      ];
    };

    editorconfig-checker.enable = true;
    end-of-file-fixer.enable = true;

    sort-file-contents = {
      enable = true;
      files = "^\\.cspell/words\\.txt$";
      settings.ignore-case = true;
    };

    trim-trailing-whitespace = {
      enable = true;
      args = [
        "--markdown-linebreak-ext=md"
      ];
    };

    # ----------------------------------------------------------------------------------------------
    # GitHub Actions
    # ----------------------------------------------------------------------------------------------
    actionlint = {
      enable = true;
      package = actionlint;
    };

    # ----------------------------------------------------------------------------------------------
    # JavaScript / TypeScript
    # ----------------------------------------------------------------------------------------------
    eslint =
      let
        inherit (config.hooks.eslint.settings) directory extensions;
        isSubdir = normalizeDirectory directory != ".";
      in
      {
        package = nodeTool {
          command = "eslint";
          inherit directory;
        };
        args = [
          "--no-warn-ignored"
          "--max-warnings=0"
        ]
        ++ lib.optionals isSubdir [ "." ];
        files = directoryFiles directory extensions;
        pass_filenames = !isSubdir;
        require_serial = true;
        settings.extensions = "\\.(js|jsx|mjs|cjs|ts|tsx|mts|cts)$";
      };

    tsc = {
      package = nodeTool {
        command = "tsc";
        directory = config.hooks.tsc.settings.directory;
      };
      entry = lib.getExe config.hooks.tsc.package;
      args = if config.hooks.tsc.settings.build then [ "-b" ] else [ "--noEmit" ];
      files = directoryFiles config.hooks.tsc.settings.directory "\\.(ts|tsx|mts|cts)$";
      pass_filenames = false;
    };

    # ----------------------------------------------------------------------------------------------
    # Markdown
    # ----------------------------------------------------------------------------------------------
    doctoc = {
      package = pkgs.doctoc;
      entry = lib.getExe config.hooks.doctoc.package;
      args = [
        "--update-only"
        "--notitle"
        "--maxlevel=3"
      ];
      files = "\\.md$";
    };

    dprint = {
      enable = true;
      package = dprint;
      entry = "${lib.getExe config.hooks.dprint.package} fmt";
      args = [
        "--config=${dprintConfig}"
        "--no-gitignore"
      ];
      files = "\\.md$";
    };

    markdownlint-cli2 = {
      enable = true;
      settings = {
        configPath = "${markdownlintCli2Config}/.markdownlint-cli2.jsonc";
        fix = true;
        no-globs = true;
      };
    };

    # ----------------------------------------------------------------------------------------------
    # Nix
    # ----------------------------------------------------------------------------------------------
    deadnix.enable = true;
    nixfmt.enable = true;
    statix.enable = true;

    # ----------------------------------------------------------------------------------------------
    # Nushell
    # ----------------------------------------------------------------------------------------------
    nu-check = {
      package = nu-check;
      entry = nuCheckEntry config.hooks.nu-check;
    };

    # ----------------------------------------------------------------------------------------------
    # Python
    # ----------------------------------------------------------------------------------------------
    mypy = {
      package = uvTool {
        command = "mypy";
        directory = config.hooks.mypy.settings.directory;
      };
      files = directoryFiles config.hooks.mypy.settings.directory "";
      pass_filenames = false;
      types_or = [
        "python"
        "pyi"
      ];
    };

    # Mirrors astral-sh/ruff-pre-commit, except that dprint owns Markdown.
    ruff = ruffHook // {
      package = ruff;
      entry = configEntry config.hooks.ruff [
        "check"
        "--fix"
      ];
      args = [
        "--force-exclude"
      ];
    };

    ruff-format = ruffHook // {
      inherit (config.hooks.ruff) package;
      entry = configEntry config.hooks.ruff-format [ "format" ];
      args = [
        "--force-exclude"
      ];
    };

    # ----------------------------------------------------------------------------------------------
    # Rust
    # ----------------------------------------------------------------------------------------------
    clippy = {
      settings = {
        denyWarnings = true;
        extraArgs = "--locked --all-targets";
        offline = false;
      };
    };

    rust-conventions = {
      package = pkgs.ast-grep;
      entry = "${lib.getExe config.hooks.rust-conventions.package} scan";
      args = [
        "--config"
        "${rustConventionsConfig}/sgconfig.yml"
      ];
      types = [ "rust" ];
    };

    # ----------------------------------------------------------------------------------------------
    # Shell
    # ----------------------------------------------------------------------------------------------
    shellcheck = {
      exclude_types = [
        "zsh"
      ];
    };

    # Formatting flags disable shfmt's EditorConfig settings.
    shfmt = {
      settings = {
        binary-next-line = true;
        case-indent = true;
        indent = 2;
        language-dialect = null;
        simplify = false;
      };
    };

    # ----------------------------------------------------------------------------------------------
    # TOML
    # ----------------------------------------------------------------------------------------------
    taplo = {
      entry = configEntry config.hooks.taplo [ "fmt" ];
      settings.configPath = projectConfig ".taplo.toml";
    };

    # ----------------------------------------------------------------------------------------------
    # Web formats
    # ----------------------------------------------------------------------------------------------
    # Markdown stays out of Prettier, which drops the blank line before nested items.
    prettier = {
      files = "\\.(js|jsx|mjs|cjs|ts|tsx|mts|cts|css|json|jsonc|ya?ml)$";
      excludes = [
        "(^|/)pnpm-lock\\.yaml$"
      ];
      settings = {
        configPath = projectConfig ".prettierrc.json";
        no-editorconfig = true;
      };
    };

    # ----------------------------------------------------------------------------------------------
    # YAML
    # ----------------------------------------------------------------------------------------------
    check-yaml.enable = true;
  };
}
