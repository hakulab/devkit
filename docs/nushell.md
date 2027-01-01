# Nushell tooling

## Package a project

After [setting up the flake], use `dk.mkNuApplication` to package a Nushell source tree. Put `<entry>.nu` at the root of `src` and import sibling modules with relative paths. The entry defaults to `pname`, so the package below starts at `src/my-tool.nu`.

```nix
packages.default = dk.mkNuApplication {
  pname = "my-tool";
  version = "0.1.0";
  src = ./src;
};
```

List the packages that provide external commands in `runtimeInputs` and any skill directories to ship in `skills`, as in the [packaging example]. To keep test code and skill fixtures out of the package, put test code in `.test.nu`, `.testlib.nu`, or `.stub.nu` files and fixtures under `fixtures/` in each skill. See the [builder] for the packaging rules.

## Package a single file

Use `dk.writeNuApplication` for a standalone script without a source tree.

```nix
packages.my-command = dk.writeNuApplication {
  name = "my-command";
  text = builtins.readFile ./my-command.nu;
  runtimeInputs = [ pkgs.git ];
};
```

## Share modules

Nushell resolves named imports at parse time, so each environment needs the same module directories for `use config-file.nu` to find the same file.

| Where                                             | Setting                                     |
| ------------------------------------------------- | ------------------------------------------- |
| Both package builders                             | `libDirs`, in search order                  |
| [Nix test check]                                  | `libDirs` in the call to `dk.nuTests`       |
| Dev shell                                         | `NU_LIB_DIRS`, absolute paths joined by `:` |
| Pre-commit hook, which runs outside the dev shell | `hooks.nu-check.settings.libDirs`           |

The [package and test example] shows how to share module directories. If a directory also contains files the package should exclude, pass a filtered source built with `lib.fileset.toSource`.

### Shared devkit modules

devkit exports its shared Nushell module directory as `dk.nuLib`.

- [`config-file.nu`][config-file]: `open-record` reads a structured file as a record and returns `{}` when the file is missing, empty, or holds another value type. `save-atomic` replaces a file atomically with optional `--mode` and `--owner` flags.
- [`env-file.nu`][env-file]: `load-env-file` parses a literal `KEY=VALUE` env file into a record without `$VAR` expansion or inline `#` comments, ignoring blank lines and full-line `#` comments while stripping matching outer single or double quotes. Unreadable, empty, or malformed files raise an error.
- [`pin-check`][pin-check]: pin-auditing helpers for checking local version pins against upstream GitHub releases, tags, and commits.
- [`test-runner.testlib.nu`][test-runner-testlib]: `run-script` runs a checked-in Nushell script in an isolated child process and returns its `complete` record. `run-script-or-bin` falls back to a given executable when the script path does not exist, such as a packaged binary on `PATH` inside `dk.nuTests`. Both `nu-test` and `dk.nuTests` add `dk.nuLib` to `NU_LIB_DIRS` automatically.

Pass `dk.nuLib` in `libDirs` for `dk.mkNuApplication` and `dk.writeNuApplication`, in `hooks.nu-check.settings.libDirs` for pre-commit checks, and in `NU_LIB_DIRS` in the dev shell.

```nix
packages.my-tool = dk.mkNuApplication {
  pname = "my-tool";
  version = "0.1.0";
  src = ./src;
  libDirs = [ dk.nuLib ];
};

preCommit = dk.preCommit {
  src = ./.;
  hooks.nu-check = {
    enable = true;
    settings.libDirs = [ dk.nuLib ];
  };
};

devShells.default = pkgs.mkShell {
  inputsFrom = [ preCommit ];
  NU_LIB_DIRS = "${dk.nuLib}";
};
```

Import the helpers by module name in Nushell scripts.

```nu
use config-file.nu [open-record save-atomic]
```

## Pass application flags

Both builders accept application defaults through `flags`, mapping each attribute name to `--<name>`.

| Value                                | Effect                                |
| ------------------------------------ | ------------------------------------- |
| String, integer, path, or derivation | Supplies one value for `--<name>`     |
| `true`                               | Enables the switch                    |
| `false` or `null`                    | Omits the flag                        |
| List                                 | Repeats the option in the order given |

Callers can override these defaults, including turning off a switch with `--verbose=false`. To fix an environment value in `writeNuApplication`, pass `--set` through `makeWrapperArgs`, as in the [single-file example].

## Pass code-like arguments

Nushell parses some script arguments as code, so the [wrapper] rejects malformed long options, bare redirection operators, and arguments starting with `...$`. Arguments supplied by `flags` or `makeWrapperArgs` bypass this check and must be trusted. For untrusted data, use stdin, an environment variable, or a file as described in the [Nushell argument conventions].

## Link skills from Home Manager

The [skill helpers] define the Home Manager option and create the file links. Set `name` to the packaged skill directory's basename so the links point to that directory.

```nix
options.programs.my-tool.skillDirectories = lib.mkOption devkit.lib.skillDirectoriesOption;

config = lib.mkIf cfg.enable {
  home.packages = [ cfg.package ];
  home.file = devkit.lib.skillLinks {
    inherit (cfg) package;
    name = "my-tool";
    directories = cfg.skillDirectories;
  };
};
```

[builder]: ../nix/mk-nu-application.nix
[config-file]: ../lib/config-file.nu
[env-file]: ../lib/env-file.nu
[Nix test check]: nu-test.md#run-the-check
[Nushell argument conventions]: https://github.com/hakulab/plugins/blob/main/plugins/hakula-languages/skills/nushell/SKILL.md#arguments
[package and test example]: ../tests/nu-tooling/lib-dirs/default.nix
[packaging example]: ../tests/nu-tooling/mk-nu-application/default.nix
[pin-check]: ../lib/pin-check/mod.nu
[setting up the flake]: flake.md
[single-file example]: ../tests/nu-tooling/write-nu-application/default.nix
[skill helpers]: ../nix/skill-links.nix
[test-runner-testlib]: ../lib/test-runner.testlib.nu
[wrapper]: ../nix/nu-wrapper.sh
