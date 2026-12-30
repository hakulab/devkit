# devkit

[![CI](https://github.com/hakulab/devkit/actions/workflows/ci.yml/badge.svg)][ci]
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)][MIT License]
![WakaTime coding time for devkit](https://wakapi.hakula.xyz/api/badge/Hakula/interval:any/project:devkit?label=wakatime)

devkit provides shared development tools for Hakula's repositories.

## Documentation

| Document               | Description                                       |
| ---------------------- | ------------------------------------------------- |
| [Nix flake]            | Flake inputs, shared helpers, dev shell           |
| [Hooks]                | Pre-commit setup and configuration                |
| [Nushell tooling]      | Application packaging, skills, and shared modules |
| [Nushell test runner]  | Tests and script checks                           |
| [CI workflow and gate] | CI checks and Workers deployment                  |
| [Releasing]            | Release a consumer project                        |
| [Releasing devkit]     | Version policy and rollback                       |
| [Renovate preset]      | Dependency updates and automerge                  |
| [GitHub conventions]   | Repository settings, rulesets, labels             |
| [Development]          | Contributor instructions                          |

## License

Copyright (c) 2026 [Hakula]. Licensed under the [MIT License].

[ci]: https://github.com/hakulab/devkit/actions/workflows/ci.yml
[CI workflow and gate]: docs/ci.md
[Development]: AGENTS.md
[GitHub conventions]: docs/github.md
[Hakula]: https://hakula.xyz
[Hooks]: docs/hooks.md
[MIT License]: LICENSE
[Nix flake]: docs/flake.md
[Nushell test runner]: docs/nu-test.md
[Nushell tooling]: docs/nushell.md
[Releasing]: docs/releasing.md
[Releasing devkit]: RELEASING.md
[Renovate preset]: docs/renovate.md
