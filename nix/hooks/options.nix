# ==================================================================================================
# Hook Options
# ==================================================================================================

{
  lib,
  normalizeDirectory,
}:

let
  directoryOption = lib.mkOption {
    type = lib.types.str;
    default = ".";
    description = "Project directory relative to the repository root.";
  };
in
{
  hookOptions =
    { hookModule, ... }:
    {
      options.hooks =
        lib.genAttrs
          [
            "ruff"
            "ruff-format"
            "taplo"
          ]
          (
            name:
            lib.mkOption {
              description = "${name} hook";
              type = lib.types.submodule {
                imports = [ hookModule ];
                options.settings.configPath = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                  description = ''
                    Configuration file path, relative to the checkout root or absolute.
                    An empty string passes no `--config`, so ${name} finds its own configuration.
                  '';
                };
              };
            }
          )
        // {
          eslint = lib.mkOption {
            type = lib.types.submodule {
              options.settings.directory = directoryOption;
            };
          };

          mypy = lib.mkOption {
            type = lib.types.submodule {
              options.settings.directory = directoryOption;
            };
          };

          nu-check = lib.mkOption {
            type = lib.types.submodule {
              options.settings.libDirs = lib.mkOption {
                type = lib.types.listOf lib.types.path;
                default = [ ];
                description = "Module directories added to `NU_LIB_DIRS` when checking Nushell files.";
              };
            };
          };

          tsc = lib.mkOption {
            description = "tsc hook";
            type = lib.types.submodule {
              imports = [ hookModule ];
              options.settings = {
                build = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Run `tsc -b` for project-reference `tsconfig.json` files.";
                };

                directory = directoryOption;
              };
            };
          };
        };
    };

  configEntry =
    hook: command:
    lib.escapeShellArgs (
      [ (lib.getExe hook.package) ]
      ++ command
      ++ lib.optionals (hook.settings.configPath != "") [
        "--config"
        hook.settings.configPath
      ]
    );

  directoryFiles =
    directory: pattern:
    let
      dir = normalizeDirectory directory;
    in
    if dir == "." then
      pattern
    else
      "^${lib.escapeRegex dir}/${if pattern == "" then "" else ".*(?:${pattern})"}";

  nuCheckEntry =
    hook:
    let
      exe = lib.getExe hook.package;
    in
    if hook.settings.libDirs == [ ] then
      exe
    else
      lib.escapeShellArgs [
        "env"
        "NU_LIB_DIRS=${lib.concatMapStringsSep ":" (dir: "${dir}") hook.settings.libDirs}"
        exe
      ];
}
