# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [13.0.1] - 2027-01-02

### Fixed

- _(workflows)_ `nix-cache.yml` now joins Tailscale with `--accept-dns=false` on GitHub-hosted runners and resets enabled macOS network services to DHCP DNS defaults after login, keeping public DNS resolution intact. Callers using `tailscale-tags` must supply a `niks3-server-url` that resolves through public DNS or uses a Tailscale IP. ([#246](https://github.com/hakulab/devkit/pull/246))

[13.0.1]: https://github.com/hakulab/devkit/compare/v13.0.0...v13.0.1

## [13.0.0] - 2027-01-01

### Breaking changes

- Removed `clippy` hook defaults from `dk.preCommit` and moved `cargo clippy --workspace --locked --all-targets` to run on every matrix OS in `rust.yml` without passing `-D warnings`. Remove `hooks.clippy` from `dk.preCommit` in `flake.nix`, include `clippy` in `rust-toolchain.toml`, and deny warnings in `.cargo/config.toml` (`[build] warnings = "deny"` on Cargo 1.97 or later) or in `Cargo.toml` `[lints]`. ([#242](https://github.com/hakulab/devkit/pull/242))

### Added

- _(ci)_ `packages.niks3-pin` now bundles `niks3`, and the `niks3-pin` action accepts optional `server_url` (defaulting to `https://niks3.hakula.xyz`), `niks3_bin`, `auth_token`, and `auth_token_script` inputs, requiring exactly one authentication method. `nix-cache.yml` adds optional `linux-runner`, `niks3-server-url`, `private-repos`, and `tailscale-tags` inputs with `CI_APP_ID`, `CI_APP_PRIVATE_KEY`, `NIKS3_AUTH_TOKEN`, `TS_OAUTH_CLIENT_ID`, and `TS_OAUTH_SECRET` secrets to support custom static-token `niks3` servers across any repository visibility and ephemeral Tailscale joins on GitHub-hosted runners. ([#240](https://github.com/hakulab/devkit/pull/240))
- _(nu)_ Added `env-file.nu` to `dk.nuLib`, exporting `load-env-file` to parse `KEY=VALUE` files into records with outer quote stripping, comment and blank-line skipping, and validation errors for unreadable, empty, or malformed entries. ([#241](https://github.com/hakulab/devkit/pull/241))

[13.0.0]: https://github.com/hakulab/devkit/compare/v12.5.0...v13.0.0

## [12.5.0] - 2026-12-30

### Added

- _(ci)_ Callers can configure `private-repos` to authenticate private HTTPS Git dependencies across `nix.yml`, `rust.yml`, `python.yml`, and `node.yml` through the new `with-private-git` composite action, which scopes `GIT_CONFIG_*` credentials to each command and keeps them off disk and out of `GITHUB_ENV`. `setup-nix` also exposes its minted GitHub App token via the `private_token` output so custom jobs can reuse it with `with-private-git`. ([#234](https://github.com/hakulab/devkit/pull/234), [#235](https://github.com/hakulab/devkit/pull/235))

[12.5.0]: https://github.com/hakulab/devkit/compare/v12.4.0...v12.5.0

## [12.4.0] - 2026-12-29

### Added

- _(hooks)_ `hooks.eslint.settings.directory` (defaulting to `"."`) runs ESLint in whole-project mode against `"."` inside a repository-relative subdirectory using `pnpm --dir` while scoping `files` to that directory, and keeps root file-argument invocations unchanged when `"."`. `hooks.tsc.settings.build` (defaulting to `false`) switches `tsc` from `--noEmit` to `-b` for TypeScript project-reference configurations. ([#231](https://github.com/hakulab/devkit/pull/231))

### Fixed

- _(hooks)_ `directoryFiles` now wraps patterns in a non-capturing group `(?:...)` so the `^<dir>/.*` prefix applies to every alternation branch in custom `settings.extensions` patterns. ([#231](https://github.com/hakulab/devkit/pull/231))

[12.4.0]: https://github.com/hakulab/devkit/compare/v12.3.0...v12.4.0

## [12.3.0] - 2026-12-29

### Added

- _(ci)_ `setup-nix` accepts optional `private_repos`, `app_id`, and `app_private_key` inputs (defaulting to `''`) to authenticate private flake inputs. When `private_repos` is set, it mints a short-lived read-only GitHub App token via `actions/create-github-app-token@v3`, appends `access-tokens = github.com=<token>` to `NIX_CONFIG` in `GITHUB_ENV` for both GitHub-hosted and preinstalled self-hosted runners, and skips `niks3` cache pushes and OIDC so private store paths are never pushed to `cache.hakula.xyz`. `nix.yml`, `node.yml`, `python.yml`, and `rust.yml` accept an optional `private-repos` input and `CI_APP_ID` / `CI_APP_PRIVATE_KEY` secrets, forwarding them to `setup-nix` across their jobs, including the `update` job in `nix.yml` and the `msrv` job in `rust.yml`. ([#229](https://github.com/hakulab/devkit/pull/229))
- _(ci)_ `python.yml` accepts optional `linux-runner`, `directory`, and `dev-shell` inputs so callers can target custom or self-hosted Linux runners and test Python packages in subdirectories or separate flake dev shells. They default to `ubuntu-latest`, `.`, and the flake's default dev shell. ([#227](https://github.com/hakulab/devkit/pull/227))
- _(hooks)_ `hooks.mypy.settings.directory` and `hooks.tsc.settings.directory` (defaulting to `"."`) run whole-project type checks in a repository-relative subdirectory and scope `files` to that subdirectory. `dk.uvTool` and `dk.nodeTool` accept either a command string or `{ command; directory ? "."; }`, passing `--directory` to `uv` or `--dir` to `pnpm` for both `passthru.prepare` and hook execution. ([#229](https://github.com/hakulab/devkit/pull/229))

### Changed

- _(ci)_ `python.yml` now inherits caller permissions so non-public callers can omit `id-token: write`, while public callers continue to grant `id-token: write` for `niks3` cache pushes and Codecov OIDC. Codecov uploads of `coverage.xml` from `directory` now run only on public repositories with `coverage` enabled. ([#227](https://github.com/hakulab/devkit/pull/227))

[12.3.0]: https://github.com/hakulab/devkit/compare/v12.2.1...v12.3.0

## [12.2.1] - 2026-12-28

### Fixed

- _(ci)_ `rust.yml` now runs `Swatinem/rust-cache` in the `rust` and `msrv` jobs only when `runner.environment == 'github-hosted'`, keeping Cargo dependency caching on GitHub-hosted runners while self-hosted runners skip it and use their local Cargo cache. Skipping the action prevents its post-job cleanup from deleting shared `$CARGO_HOME/registry/src/*` and breaking concurrent Cargo builds on sibling runners. ([#223](https://github.com/hakulab/devkit/pull/223))

[12.2.1]: https://github.com/hakulab/devkit/compare/v12.2.0...v12.2.1

## [12.2.0] - 2026-12-25

### Added

- _(ci)_ `node.yml` accepts optional `linux-runner`, `directory`, and `dev-shell` inputs so callers can target custom or self-hosted Linux runners and test Node packages in subdirectories or separate flake dev shells. They default to `ubuntu-latest`, `.`, and the flake's default dev shell. ([#216](https://github.com/hakulab/devkit/pull/216))
- _(ci)_ Consumers can deploy local self-hosted Linux runners using the Docker Compose template under `templates/self-hosted-runner/`, which pairs a shared `nix-daemon` with a minimal runner image (including `zstd` and `gh` from GitHub's apt repository) and a `bootstrap.nu` script that registers the runner with a transient token and supports `--re-register`. ([#212](https://github.com/hakulab/devkit/pull/212), [#214](https://github.com/hakulab/devkit/pull/214))

### Changed

- _(ci)_ `node.yml` now inherits caller permissions so non-public callers can omit `id-token: write`, while public callers continue to grant `id-token: write` for `niks3` cache pushes and Codecov OIDC. Codecov uploads from `directory` now run only on public repositories with `coverage` enabled. ([#216](https://github.com/hakulab/devkit/pull/216))

### Fixed

- _(dprint)_ `dprint-plugin-markdown` packages the pinned `0.29.0` WASM binary directly with `stdenvNoCC.mkDerivation`, keeping it in sync with `dprint.json` and fixing builds on `nixpkgs` revisions where `pkgs.dprint-plugins.dprint-plugin-markdown` switched to `buildRustPackage`. ([#218](https://github.com/hakulab/devkit/pull/218))

[12.2.0]: https://github.com/hakulab/devkit/compare/v12.1.0...v12.2.0

## [12.1.0] - 2026-12-22

### Added

- _(ci)_ `nix.yml` and `rust.yml` accept an optional `linux-runner` input (defaulting to `ubuntu-latest`) to target a custom or self-hosted runner label for Linux jobs, including the `update` job in `nix.yml` and the `msrv` job in `rust.yml`. ([#211](https://github.com/hakulab/devkit/pull/211))

[12.1.0]: https://github.com/hakulab/devkit/compare/v12.0.0...v12.1.0

## [12.0.0] - 2026-12-21

### Breaking changes

- _(ci)_ Folded `nix-update.yml` into `nix.yml` and removed the standalone `nix-update.yml` workflow. On same-repository `renovate[bot]` pull requests, `nix.yml` now refreshes `flake.lock` automatically and updates Nix package hashes when `update-packages` is set. Pass `secrets: inherit` on the `nix` job with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` configured, and set `update-packages` if your repository refreshes package hashes. In the `nix-update` composite action, `app-slug` is now required, `packages` defaults to `''`, and `authors`, `commit-message`, `commit-author-name`, `commit-author-email`, `extra-args`, and the `github-actions[bot]` fallback were removed. ([#206](https://github.com/hakulab/devkit/pull/206), [#208](https://github.com/hakulab/devkit/pull/208), [#209](https://github.com/hakulab/devkit/pull/209))
- _(ci)_ Removed unused inputs across reusable workflows and composite actions: `wrangler-environment`, `d1-database`, `artifact-path`, `sparse-checkout`, and `submodules` from `workers-deploy.yml`, `sparse-checkout` and `submodules` from `node.yml`, `python.yml`, and `rust.yml`, `niks3_server_url` from `setup-nix`, and `server_url` from `niks3-pin`. The `validate-inputs` action now requires `macos` and no longer accepts an unset value. Remove any deleted inputs from caller workflows and pass `macos` explicitly when calling `validate-inputs`. ([#209](https://github.com/hakulab/devkit/pull/209))

### Added

- _(renovate)_ The shared Renovate preset in `default.json` now ignores `hakula-ci-bot[bot]` commits via `gitIgnoredAuthors` so Renovate rebases and automerges pull requests after automated Nix updates without per-repository overrides. ([#207](https://github.com/hakulab/devkit/pull/207))

### Changed

- _(ci)_ `homebrew.yml` now treats `tap-repository` as optional and defaults it to `homebrew-tap`. ([#209](https://github.com/hakulab/devkit/pull/209))

[12.0.0]: https://github.com/hakulab/devkit/compare/v11.0.0...v12.0.0

## [11.0.0] - 2026-12-21

### Breaking changes

- _(hooks)_ `markdownlintConfig` now exports `.markdownlint.json` as strict JSON instead of `.markdownlint.jsonc` with comments. Update any caller references from `.markdownlint.jsonc` to `.markdownlint.json` and remove comments from custom overrides. ([#204](https://github.com/hakulab/devkit/pull/204))

[11.0.0]: https://github.com/hakulab/devkit/compare/v10.0.0...v11.0.0

## [10.0.0] - 2026-12-21

### Breaking changes

- _(ci)_ `nix.yml` and `rust.yml` (including the MSRV job) now run the new `free-disk-space` action before `setup-nix` on GitHub-hosted Linux runners, removing the preinstalled Android SDK, Azure CLI, Boost, CodeQL, .NET, GHC, GraalVM, Java, Julia, and Swift toolchains in parallel. Builds that depend on these tools must supply them through Nix or their own environment. Custom jobs can call `free-disk-space` directly before `setup-nix` and before installing anything under `/usr/local/julia*`. ([#202](https://github.com/hakulab/devkit/pull/202))

[10.0.0]: https://github.com/hakulab/devkit/compare/v9.1.0...v10.0.0

## [9.1.0] - 2026-12-20

### Changed

- _(ci)_ `nix.yml` and `rust.yml` now default `macos` to `never`, matching `node.yml` and `python.yml`. Callers opt in with `macos: non-pr` or `macos: always`. ([#200](https://github.com/hakulab/devkit/pull/200))
- _(ci)_ `nix-cache.yml` and `release.yml`'s `nix-cache` job now inherit caller permissions so non-public callers can omit `id-token: write`. Public callers continue to grant `id-token: write` for `niks3` cache pushes and pins. ([#199](https://github.com/hakulab/devkit/pull/199))

[9.1.0]: https://github.com/hakulab/devkit/compare/v9.0.0...v9.1.0

## [9.0.0] - 2026-12-19

### Breaking changes

- _(ci)_ `rust.yml` now runs `cargo doc` on Linux. Fix documentation warnings if your project treats them as errors. ([#196](https://github.com/hakulab/devkit/pull/196))
- _(ci)_ If the repository root contains `deny.toml`, `rust.yml` also runs `cargo deny` on Linux. Add `pkgs.cargo-deny` to the default dev shell and resolve any policy violations. ([#196](https://github.com/hakulab/devkit/pull/196))
- _(ci)_ `nix.yml` and `rust.yml` now inherit caller permissions. Grant the calling job `contents: read` and add `id-token: write` only on public repositories. ([#196](https://github.com/hakulab/devkit/pull/196))
- _(ci)_ `setup-nix` now gives non-public repositories read-only cache access. Run `niks3-pin` steps that use its outputs only when `github.event.repository.visibility == 'public'`. Keep required builds in separate steps so they still run without pinning. ([#196](https://github.com/hakulab/devkit/pull/196))
- _(github)_ `github ruleset` no longer accepts `--private`. For private repositories, drop the flag on GitHub Pro, Team, or Enterprise and skip the command on GitHub Free. The `settings` command still accepts the flag. ([#195](https://github.com/hakulab/devkit/pull/195))

### Fixed

- _(github)_ If the ruleset lookup fails, `github ruleset` stops before trying to create a new ruleset. ([#195](https://github.com/hakulab/devkit/pull/195))

### Changed

- _(ci)_ `rust.yml` measures coverage and uploads it to Codecov only on public repositories with coverage enabled. Otherwise it runs `cargo test`. ([#196](https://github.com/hakulab/devkit/pull/196))

[9.0.0]: https://github.com/hakulab/devkit/compare/v8.2.0...v9.0.0

## [8.2.0] - 2026-12-17

### Added

- _(ci)_ Consumers can call the reusable `nix-update.yml` workflow (backed by the `nix-update` composite action and `packages.nix-update`) to refresh Nix fixed-output derivation hashes (`fetchPnpmDeps`, `vendorHash`, `npmDepsHash`, `cargoHash`) on same-repository pull requests, with pull request author allowlisting (`renovate[bot]` by default), GitHub App (`APP_ID` / `APP_PRIVATE_KEY`) or PAT (`TOKEN`) authentication so pushed commits re-trigger CI, and an anti-loop `HEAD` commit email guard. ([#192](https://github.com/hakulab/devkit/pull/192))

[8.2.0]: https://github.com/hakulab/devkit/compare/v8.1.0...v8.2.0

## [8.1.0] - 2026-12-17

### Added

- _(hooks)_ Consumers can enable the opt-in `rust-conventions` pre-commit hook (`hooks.rust-conventions.enable = true`) to run five `ast-grep` rules on Rust files (`rust-function-scoped-use`, `rust-indoc-closing-layout`, `rust-indoc-trim`, `rust-let-underscore`, and `rust-qualified-macro`), with inline `// ast-grep-ignore: <rule-id>` suppressions supported. ([#188](https://github.com/hakulab/devkit/pull/188))

### Fixed

- _(nushell)_ `tagged-ci` validates its parsed JSON payload shape so empty stdout, `"null"`, plain text, or malformed objects report a clear action error. ([#189](https://github.com/hakulab/devkit/pull/189))
- _(nushell)_ `workers` removes its temporary `WRANGLER_OUTPUT_FILE_PATH` file on early exit or `pnpm` failure. ([#189](https://github.com/hakulab/devkit/pull/189))

[8.1.0]: https://github.com/hakulab/devkit/compare/v8.0.0...v8.1.0

## [8.0.0] - 2026-12-16

### Breaking changes

- _(ci)_ `nix.yml`, `rust.yml`, `node.yml`, and `python.yml` replace the boolean `macos` input (`true` / `false`) with a tri-state string mode (`always`, `non-pr`, or `never`), validated before checkout by `.github/actions/validate-inputs`. `nix.yml` and `rust.yml` default to `non-pr` (skipping macOS on `pull_request` events while running it on pushes and manual dispatches), and `node.yml` and `python.yml` default to `never`. Callers passing `macos: true` must migrate to `macos: always` (or omit it to use `non-pr`), callers passing `macos: false` must migrate to `macos: never`, and callers relying on macOS pull-request checks or Codecov `after_n_builds: 2` must set `macos: always`. ([#186](https://github.com/hakulab/devkit/pull/186))

[8.0.0]: https://github.com/hakulab/devkit/compare/v7.0.1...v8.0.0

## [7.0.1] - 2026-12-13

### Fixed

- _(niks3-pin)_ `niks3-pin` now executes `AUTH_TOKEN_SCRIPT` through `sh -c` with `bash` included in `packages.niks3-pin`'s runtime inputs, so shell command strings with arguments exported by `Mic92/niks3-action@v1` (such as `node <script>`) no longer fail to spawn when fetching OIDC auth tokens. ([#183](https://github.com/hakulab/devkit/pull/183))

[7.0.1]: https://github.com/hakulab/devkit/compare/v7.0.0...v7.0.1

## [7.0.0] - 2026-12-12

### Breaking changes

- _(ci)_ `setup-nix`, `flake.nix`, and all reusable workflows replace Cachix (`hakula.cachix.org`) with the self-hosted `niks3` binary cache (`https://cache.hakula.xyz` and `https://niks3.hakula.xyz`) via `Mic92/niks3-action@v1`. `setup-nix` removes the `cachix_auth_token` input and exposes `niks3_binary_dir` and `niks3_auth_token_script` outputs, and `niks3-pin` replaces `cachix-pin`. Callers must drop `CACHIX_AUTH_TOKEN` inputs and secrets from `setup-nix`, `nix.yml`, `node.yml`, `python.yml`, `rust.yml`, `workers-deploy.yml`, `nix-cache.yml`, and `release.yml`, grant `id-token: write` to jobs calling `nix.yml`, `node.yml`, `python.yml`, `rust.yml`, `workers-deploy.yml`, `nix-cache.yml`, and `release.yml` for GitHub OIDC uploads, and migrate `cachix-pin` calls to `niks3-pin`. ([#177](https://github.com/hakulab/devkit/pull/177))

### Added

- _(nushell)_ `dk.nuLib` exports devkit's shared Nushell modules and `nu-test` appends it to `NU_LIB_DIRS` automatically. Consumers can import `config-file` (`open-record`, `save-atomic`) for atomic config I/O and `test-runner.testlib.nu` (`run-script`) to run checked-in Nushell scripts in isolated child processes during tests. ([#178](https://github.com/hakulab/devkit/pull/178))

[7.0.0]: https://github.com/hakulab/devkit/compare/v6.0.0...v7.0.0

## [6.0.0] - 2026-12-09

### Breaking changes

- _(workers)_ The reusable `workers-cleanup.yml` workflow now requires `permissions.pull-requests: write` (raised from `read`) so it can update the preview comment when a pull request closes. `workers-preview.yml` removes the unused `comment`, `comment-marker`, `sparse-checkout`, and `submodules` inputs, and `workers-cleanup.yml` removes `sparse-checkout` and `submodules`. Callers must grant `pull-requests: write` to their preview cleanup workflow and remove any references to those dropped inputs. ([#171](https://github.com/hakulab/devkit/pull/171))

### Added

- _(workers)_ `scripts/workers.nu` and the `workers` action emit `short-sha` and `deploy-time` outputs on preview deployments. ([#171](https://github.com/hakulab/devkit/pull/171))

### Changed

- _(workers)_ `workers-preview.yml` and `workers-cleanup.yml` replace inline `actions/github-script` comment logic with `marocchino/sticky-pull-request-comment@v3` using a fixed `workers-preview` header. Preview comments render as a `Site preview` table with latest and commit preview links, a UTC deploy timestamp, and deploy logs, and `workers-cleanup.yml` updates the existing comment in place on pull request close without creating a new comment when none exists. ([#171](https://github.com/hakulab/devkit/pull/171))

[6.0.0]: https://github.com/hakulab/devkit/compare/v5.0.0...v6.0.0

## [5.0.0] - 2026-12-07

### Breaking changes

- _(workers)_ The reusable `workers-cleanup.yml` workflow and `workers` action now require `pull_request: closed` instead of `pull_request_target: closed`, avoiding GitHub's default `pull_request_target` Actions policy block on public repositories. Callers must update their preview cleanup workflow trigger from `pull_request_target` to `pull_request`, and `workers-preview.yml` skips `closed` events. ([#168](https://github.com/hakulab/devkit/pull/168))

### Fixed

- _(ci)_ `tag.yml` avoids SIGPIPE (`141`) under `pipefail` when listing stable tags, `workers-preview.yml` trims and rejects empty `comment-marker` values so they cannot overwrite unrelated bot comments, and `nix.yml`, `python.yml`, `node.yml`, and `rust.yml` mark `CACHIX_AUTH_TOKEN` as `required: false`. ([#167](https://github.com/hakulab/devkit/pull/167))

[5.0.0]: https://github.com/hakulab/devkit/compare/v4.0.0...v5.0.0

## [4.0.0] - 2026-12-06

### Breaking changes

- _(renovate)_ The shared Renovate preset groups major updates for Cargo and npm under `Rust dependencies (major)` and `Node dependencies (major)` with `automerge` enabled by default. Consumers that need manual review or Nix fetcher hash refreshes (such as `fetchPnpmDeps` with `--prod` or full-lockfile fetchers) must set `automerge: false` for the affected updates as documented in `docs/renovate.md`. ([#163](https://github.com/hakulab/devkit/pull/163))

### Added

- _(ci)_ The reusable `workers-preview.yml` workflow deploys per-PR Cloudflare Workers previews on trusted same-repository, non-Dependabot pull requests, supporting optional prebuilt artifact downloads and sticky pull request comments for preview and deployment URLs. The companion `workers-cleanup.yml` workflow removes those preview deployments on `pull_request_target: closed` from the trusted base checkout while sharing the `preview-<number>` concurrency group. ([#164](https://github.com/hakulab/devkit/pull/164))
- _(ci)_ `workers-deploy.yml` accepts optional `directory`, `dev-shell`, `wrangler-environment`, `d1-database`, `artifact-name`, `artifact-path`, `sparse-checkout`, `submodules`, and `concurrency-group` inputs, adds an optional `CACHIX_AUTH_TOKEN` secret, and makes `CLOUDFLARE_ACCOUNT_ID` optional when Wrangler configures `account_id`. The workflow now checks out `github.sha` explicitly and delegates frozen pnpm installs to the `workers` action. ([#164](https://github.com/hakulab/devkit/pull/164))
- _(ci)_ The `workers` action accepts optional `dev-shell` (flake dev shell attribute) and `install` (`'true'` runs `pnpm install --frozen-lockfile` before Wrangler) inputs, and batches install, remote D1 migration, and Wrangler commands into a single `nix develop --print-build-logs` invocation. ([#162](https://github.com/hakulab/devkit/pull/162), [#164](https://github.com/hakulab/devkit/pull/164))

### Fixed

- _(ci)_ Preview cleanup in the `workers` action preserves the failing command's exit code when pnpm or Wrangler fails without emitting a `command-failed` `code`, avoiding a Nushell missing-column error. ([#164](https://github.com/hakulab/devkit/pull/164))

[4.0.0]: https://github.com/hakulab/devkit/compare/v3.10.2...v4.0.0

## [3.10.2] - 2026-12-06

### Changed

- _(ci)_ `setup-nix` uses `cachix/cachix-action` v18, which installs a pinned Cachix CLI version (1.15.0 by default, or 1.11.1 on Intel Macs). ([#157](https://github.com/hakulab/devkit/pull/157))
- _(flake)_ `devkit`'s default `nixpkgs` input tracks `nixos-26.11`. Downstream repositories using `inputs.nixpkgs.follows` are unaffected, and the minimum supported `nixpkgs` release remains `26.05`. ([#158](https://github.com/hakulab/devkit/pull/158))

### Fixed

- _(ci)_ The reusable `rust.yml` workflow includes `flake.lock` in the `Swatinem/rust-cache` key for both the `rust` and `msrv` jobs, so cached `target/` build-script binaries no longer fail on Linux due to stale `/nix/store` dynamic-linker paths after `nixpkgs` updates that leave `rust-toolchain.toml` unchanged. ([#160](https://github.com/hakulab/devkit/pull/160))

[3.10.2]: https://github.com/hakulab/devkit/compare/v3.10.1...v3.10.2

## [3.10.1] - 2026-11-30

### Changed

- **renovate**: disable the `rust-toolchain` manager by default so `rust-toolchain.toml` stays aligned with `flake.lock`'s `rust-overlay` ([#153](https://github.com/hakulab/devkit/pull/153))

[3.10.1]: https://github.com/hakulab/devkit/compare/v3.10.0...v3.10.1

## [3.10.0] - 2026-11-29

### Added

- _(hooks)_ Editors and CLI runs can use devkit's shared `.markdownlint.jsonc` rules and portable `dprint.json`. Nix consumers can use `dk.dprint` and `dk.dprintConfig` to match the hook's Markdown formatter. ([#149](https://github.com/hakulab/devkit/pull/149))

[3.10.0]: https://github.com/hakulab/devkit/compare/v3.9.0...v3.10.0

## [3.9.0] - 2026-11-28

### Added

- _(nushell)_ Repositories can audit their own version pins with the shared `pin-check` module. Add `"${devkit}/lib"` from the locked devkit input to the Nushell module search paths and import it with `use pin-check`. Listing works offline, and checks distinguish current pins, stale pins, and incomplete audits. ([#147](https://github.com/hakulab/devkit/pull/147))

[3.9.0]: https://github.com/hakulab/devkit/compare/v3.8.3...v3.9.0

## [3.8.3] - 2026-11-26

### Fixed

- _(hooks)_ `preCommit.shellHook` no longer prints anything when all hooks succeed, while still showing output on failure. ([#143](https://github.com/hakulab/devkit/pull/143))

[3.8.3]: https://github.com/hakulab/devkit/compare/v3.8.2...v3.8.3

## [3.8.2] - 2026-11-23

### Fixed

- _(hooks)_ Baseline `prettier` and `flake-check` hooks now exclude `testdata/`, `__snapshots__/`, and `__fixtures__/` directories, so repositories with test fixtures or snapshot files are no longer rewritten or rejected. ([#139](https://github.com/hakulab/devkit/pull/139))

[3.8.2]: https://github.com/hakulab/devkit/compare/v3.8.1...v3.8.2

## [3.8.1] - 2026-11-23

### Changed

- _(ci)_ The reusable workflows install Nix 2.36.0 through `cachix/install-nix-action` v32. ([#135](https://github.com/hakulab/devkit/pull/135))

### Fixed

- _(renovate)_ The shared preset ignores `**/fixtures/**`, so the custom regex manager no longer reports hidden Unicode in test fixtures that contain intentional full-width characters. A consumer's top-level `ignorePaths` still replaces the preset's list, and the Renovate guide explains how to add exclusions for built-in and custom managers. ([#136](https://github.com/hakulab/devkit/pull/136))
- _(renovate)_ Renovate holds `typescript` below v7 for the npm datasource until `typescript-eslint` supports TypeScript 7.0, so it no longer opens a major update that no TypeScript consumer can merge. The Renovate guide scopes the automerge opt-out to runtime dependencies when a package uses `fetchPnpmDeps` with `--prod`, and describes how runtime minor and patch updates can move to their own group so `devDependencies` updates still automerge. ([#137](https://github.com/hakulab/devkit/pull/137))

[3.8.1]: https://github.com/hakulab/devkit/compare/v3.8.0...v3.8.1

## [3.8.0] - 2026-11-23

### Added

- _(ci)_ `cachix-pin` accepts `keep-days` as an alternative to `keep-revisions` so callers can expire cached revisions after a fixed number of days instead of keeping a revision count. `nix-cache.yml` sets `keep-days: 30` on tagged release pins, and `cachix-pin` now runs from a Nushell package exposed by the devkit flake. ([#132](https://github.com/hakulab/devkit/pull/132))

### Changed

- _(ci)_ `ci-result`, `publish-release`, and `tagged-ci` now run their helper scripts on Nushell via `hustcer/setup-nu@v3` instead of Bash and `jq`. ([#133](https://github.com/hakulab/devkit/pull/133))

[3.8.0]: https://github.com/hakulab/devkit/compare/v3.7.1...v3.8.0

## [3.7.1] - 2026-11-22

### Changed

- Devkit moved to the `hakulab` GitHub organization. Update action and reusable workflow references to `hakulab/devkit`, since GitHub Actions requires the new owner after the transfer. Use `hakulab/devkit` for flake inputs and Renovate preset references as well. ([#130](https://github.com/hakulab/devkit/pull/130))

### Fixed

- _(renovate)_ The shared preset detects Devkit major-tag references under `hakulab/devkit` and groups their updates together. ([#130](https://github.com/hakulab/devkit/pull/130))

[3.7.1]: https://github.com/hakulab/devkit/compare/v3.7.0...v3.7.1

## [3.7.0] - 2026-11-22

### Added

- _(ci)_ `workers-deploy.yml` deploys a Cloudflare Worker from the repository root using the package's `deploy` script after checking that the default branch still points to the triggering commit. Jobs with their own build can call the `workers` action to deploy a branch with optional remote D1 migrations beforehand, deploy previews for trusted pull requests, and remove them when the pull requests close. ([#128](https://github.com/hakula139/devkit/pull/128))

[3.7.0]: https://github.com/hakula139/devkit/compare/v3.6.0...v3.7.0

## [3.6.0] - 2026-11-20

### Added

- _(nushell)_ `mkNuApplication` and `writeNuApplication` accept `libDirs` and pass them via `--include-path` so packaged scripts can `use` external modules by name without rewriting relative paths. `dk.nuTests` and `hooks.nu-check.settings.libDirs` accept the same list and configure `NU_LIB_DIRS`, while `nu-test` and `nu-check` forward `NU_LIB_DIRS` to the Nushell processes they start. ([#126](https://github.com/hakula139/devkit/pull/126))

[3.6.0]: https://github.com/hakula139/devkit/compare/v3.5.0...v3.6.0

## [3.5.0] - 2026-11-19

### Added

- _(ci)_ `cachix-pin` action builds flake outputs, pushes them to the `hakula` Cachix cache, and pins each one under a name. Callers pin named store paths without hand-writing the `nix build`, `cachix push`, and `cachix pin` loop. Each pin keeps two revisions by default. ([#124](https://github.com/hakula139/devkit/pull/124))

[3.5.0]: https://github.com/hakula139/devkit/compare/v3.4.1...v3.5.0

## [3.4.1] - 2026-11-17

### Fixed

- _(nushell)_ `nu-test` reports consecutive or trailing spaces in `test <behavior>` names and non-UTF-8 stubs as `(load)` failures, strips only the trailing `.stub.nu` suffix, skips directory stubs, and removes scratch directories when planning fails. `nu-check` uses `--no-config-file` and `--` before target paths so leading-dash filenames check as operands. `dk.nuTests` rejects a `src` with no `.test.nu` files at evaluation. ([#120](https://github.com/hakula139/devkit/pull/120))
- _(nushell)_ `mkNuApplication` and `writeNuApplication` use `pkgs.buildPackages.makeShellWrapper` for cross and static package sets, shell-escape wrapper paths, and prepend `runtimeInputs` to `PATH` before `--add-flag` options. ([#120](https://github.com/hakula139/devkit/pull/120))

[3.4.1]: https://github.com/hakula139/devkit/compare/v3.4.0...v3.4.1

## [3.4.0] - 2026-11-15

### Added

- _(ci)_ Release workflows can call `homebrew.yml` to notify a Homebrew tap under the same owner after publication. The workflow dispatches the formula and unchanged release tag to the tap's update workflow. ([#118](https://github.com/hakula139/devkit/pull/118))

[3.4.0]: https://github.com/hakula139/devkit/compare/v3.3.3...v3.4.0

## [3.3.3] - 2026-11-15

### Fixed

- _(ci)_ Rust, Node, and Python jobs use GitHub's six-hour limit and print builder logs so native cold builds can continue past 30 minutes with visible progress. Rust builds its default and MSRV dev shells before Cargo cache discovery. ([#116](https://github.com/hakula139/devkit/pull/116))

[3.3.3]: https://github.com/hakula139/devkit/compare/v3.3.2...v3.3.3

## [3.3.2] - 2026-11-15

### Fixed

- _(ci)_ The reusable Nix job uses GitHub's six-hour limit so native cold builds can continue past one hour. Dev-shell commands print builder logs to show compilation and test progress. ([#114](https://github.com/hakula139/devkit/pull/114))

[3.3.2]: https://github.com/hakula139/devkit/compare/v3.3.1...v3.3.2

## [3.3.1] - 2026-11-15

### Fixed

- _(hooks)_ actionlint no longer hangs on macOS when passing workflow scripts to ShellCheck. ([#112](https://github.com/hakula139/devkit/pull/112))

[3.3.1]: https://github.com/hakula139/devkit/compare/v3.3.0...v3.3.1

## [3.3.0] - 2026-11-15

### Added

- _(pnpm)_ Add `@hakula139/pnpm-plugin-devkit` as a pnpm configuration dependency to apply the `@hakula139/*` release-age exception across local installs, hooks, and CI. Explicit caller settings and pnpm's default third-party release-age policy stay unchanged. ([#108](https://github.com/hakula139/devkit/pull/108))

[3.3.0]: https://github.com/hakula139/devkit/compare/v3.2.3...v3.3.0

## [3.2.3] - 2026-11-14

### Fixed

- _(hooks)_ dprint no longer skips tracked Markdown files matched by Git ignore rules. ([#105](https://github.com/hakula139/devkit/pull/105))

[3.2.3]: https://github.com/hakula139/devkit/compare/v3.2.2...v3.2.3

## [3.2.2] - 2026-11-14

### Fixed

- _(release)_ Concurrent release workflows no longer let an older release move the major tag backward. ([#102](https://github.com/hakula139/devkit/pull/102))

### Changed

- _(ci)_ The shared checkouts no longer retain a repository Git credential after checkout. Checkout still authenticates its own fetch, including sparse checkouts and submodules, and the major-tag job keeps the credential its authenticated push needs. ([#99](https://github.com/hakula139/devkit/pull/99))

[3.2.2]: https://github.com/hakula139/devkit/compare/v3.2.1...v3.2.2

## [3.2.1] - 2026-11-12

### Fixed

- _(cspell)_ This repository's cspell configuration excludes `.git`, keeping Git internals out of spelling results. ([#94](https://github.com/hakula139/devkit/pull/94))
- _(hooks)_ dprint preserves relative indentation and blank lines in fenced code blocks, keeps inline display math in its paragraph, and leaves HTML unchanged while continuing to normalize other Markdown. ([#95](https://github.com/hakula139/devkit/pull/95))

[3.2.1]: https://github.com/hakula139/devkit/compare/v3.2.0...v3.2.1

## [3.2.0] - 2026-11-11

### Added

- _(ci)_ `nix.yml` and the language workflows take optional `sparse-checkout` and `submodules` inputs, passed to `actions/checkout`, so a repository with a large payload checks out only the paths it needs and a repository whose dev shell needs submodules checks them out. A non-empty `sparse-checkout` uses non-cone mode, so a negative pattern such as `!/payload/` excludes a path, while the empty default keeps the previous full checkout. `submodules` defaults to `false`, which leaves submodules uninitialized, and `true` checks out first-level submodules only. ([#81](https://github.com/hakula139/devkit/pull/81))
- _(nushell)_ `mkNuApplication` and `writeNuApplication` take `flags`, turning each attribute into the application option `--<name>` and its value: `true` passes a bare switch, a list repeats the option in list order, and `false` or `null` passes nothing. Generated arguments precede raw `makeWrapperArgs` and the caller's arguments. `docs/nushell.md` describes the value forms. ([#88](https://github.com/hakula139/devkit/pull/88))

### Changed

- _(hooks)_ The shared `.editorconfig` sets UTF-8 encoding, LF line endings, a final newline, and no trailing whitespace for every file, so a repository that copies it verbatim gets checker coverage whatever file types its tree holds. `editorconfig-checker` now fails on CRLF line endings, a detected non-UTF-8 encoding, a missing final newline, and trailing whitespace outside Markdown, which keeps its two-space hard breaks. Exclude binary payloads such as age files through `hooks.editorconfig-checker.excludes`. ([#89](https://github.com/hakula139/devkit/pull/89))
- _(hooks)_ Prettier's baseline `files` covers CSS, so a repository that enables the hook also formats `.css` files. ([#78](https://github.com/hakula139/devkit/pull/78))

### Fixed

- _(hooks)_ Entering the dev shell replaces an existing Git hook with prek's shim instead of leaving prek in migration mode, so commits and pushes no longer fail in a clone whose hooks another tool installed. A clone already in migration mode recovers on its next dev shell entry. ([#77](https://github.com/hakula139/devkit/pull/77))
- _(nushell)_ A packaged skill no longer includes `fixtures` directories, so golden-file fixtures kept beside a skill's scripts stay out of `share/skills/<name>/`. ([#86](https://github.com/hakula139/devkit/pull/86))

[3.2.0]: https://github.com/hakula139/devkit/compare/v3.1.0...v3.2.0

## [3.1.0] - 2026-11-10

### Added

- _(ci)_ The reusable `python.yml`, `node.yml`, and `rust.yml` workflows run a repository's tests with Codecov coverage, plus doc tests and an optional MSRV check in `rust.yml`, and are called like `nix.yml`. Codecov authenticates through OIDC, so the calling job grants `id-token: write`, even with `coverage: false`, and no `CODECOV_TOKEN` secret is needed. `docs/ci.md` sets the conventions for a repository's own CI jobs, including job ids and names, tool flags kept in the tool's configuration, and which checks belong in `nix flake check`. ([#61](https://github.com/hakula139/devkit/pull/61), [#73](https://github.com/hakula139/devkit/pull/73))
- _(nushell)_ `dk.writeNuApplication { name, text, runtimeInputs, makeWrapperArgs, meta }` builds a single-file Nushell command, shaped like `writeShellApplication` and guarded like `mkNuApplication`. ([#63](https://github.com/hakula139/devkit/pull/63))
- _(github)_ `settings --private` and `ruleset --private` skip what GitHub lacks for a private repository, namely private vulnerability reporting, secret scanning, and the ruleset, printing a note for each. ([#55](https://github.com/hakula139/devkit/pull/55))
- _(release)_ When `.claude-plugin/plugin.json` sets a `version`, `release.yml` fails unless it matches the package version. ([#70](https://github.com/hakula139/devkit/pull/70))
- _(renovate)_ The devkit major update also bumps the refs in every Markdown file except `CHANGELOG.md`, and in both Markdown and `flake.nix` it matches `uses: hakula139/devkit/...@vN`, `github>hakula139/devkit#vN`, and `github.com/hakula139/devkit/blob/vN` or `tree/vN` besides `github:hakula139/devkit/vN`. ([#68](https://github.com/hakula139/devkit/pull/68))

### Changed

- _(hooks)_ The baseline enables `actionlint`, `check-yaml`, `cspell`, `deadnix`, `dprint`, `editorconfig-checker`, `markdownlint-cli2`, `nixfmt`, `sort-file-contents`, and `statix` by default, so a repository that left them off gets their findings after updating. `cspell` needs a `cspell.json` with a project dictionary, and `hooks.<name>.enable = false` turns any of them off. ([#54](https://github.com/hakula139/devkit/pull/54))
- _(hooks)_ `mkLib` takes Ruff and uv from the consumer's nixpkgs only at 0.17 and 0.13 or later, and otherwise from devkit's `nixpkgs-unstable`, which replaces nixos-26.05's Ruff 0.15.14 and uv 0.11.21 with 0.17.3 and 0.13.5. The newer Ruff may reformat code or report new findings. `ruff-format.package` defaults to `hooks.ruff.package`, so `hooks.ruff.package = dk.uvTool "ruff"` runs the `uv.lock` Ruff for both hooks, and `dk.uvToolchain.uv` exposes the uv that `dk.uvTool` runs. ([#61](https://github.com/hakula139/devkit/pull/61))
- _(github)_ `ruleset` takes extra required checks after the repository, binding a bare context to GitHub Actions and `CONTEXT@APP-ID` to that app, for example `codecov/patch@254`. `--config` is removed. ([#67](https://github.com/hakula139/devkit/pull/67))
- _(github)_ The shared ruleset requires linear history, allows only squash merges, dismisses stale approvals on push, and no longer requires a branch to be up to date before merging. Before reapplying it with `ruleset`, confirm that the repository merges by squash only. ([#65](https://github.com/hakula139/devkit/pull/65))

### Fixed

- _(hooks)_ The dev shell hook reports on stderr, so `nix develop -c <cmd>` prints only the command's output on stdout, and `Swatinem/rust-cache` probing through `nix develop -c` no longer fails. ([#74](https://github.com/hakula139/devkit/pull/74))
- _(nushell)_ `mkNuApplication` commands, `nu-check`, `nu-test`, `changelog`, and `github` reject arguments that Nushell would parse as code, exiting 1 before Nushell runs. `docs/nushell.md` lists the rejected shapes. ([#62](https://github.com/hakula139/devkit/pull/62))
- _(setup-nix)_ Substituters that a caller adds through `extra_nix_config` now take effect. A plain `substituters` or `trusted-public-keys` line there replaces the `hakula` cache. ([#60](https://github.com/hakula139/devkit/pull/60))

[3.1.0]: https://github.com/hakula139/devkit/compare/v3.0.1...v3.1.0

## [3.0.1] - 2026-11-10

### Fixed

- _(hooks)_ `run-hooks` no longer runs a hook twice when git-hooks.nix assigns it to both the `pre-commit` and `pre-push` stages, as it does `trim-trailing-whitespace`. ([#52](https://github.com/hakula139/devkit/pull/52))

[3.0.1]: https://github.com/hakula139/devkit/compare/v3.0.0...v3.0.1

## [3.0.0] - 2026-11-09

### Breaking changes

- _(hooks)_ `preCommit` takes one `hooks` set and returns the dev shell, which runs every hook at commit time. `devHooks` and the `check` and `shell` outputs are removed, and `nix flake check` no longer runs hooks. `nix.yml` runs `nix develop -c run-hooks` on Linux and builds the dev shell on macOS, so `devShells.default` must include `preCommit`. Replace `preCommit.shell` with `preCommit` in `inputsFrom` and delete `checks.pre-commit = preCommit.check;`:

  ```nix
  devShells.default = pkgs.mkShell {
    inputsFrom = [ preCommit ];
  };
  ```

  Move every `devHooks` entry into `hooks`, delete CI steps that ran a hook's tool or installed its lockfile only for that hook, and verify locally with `nix develop -c run-hooks` as well as `nix flake check`. ([#49](https://github.com/hakula139/devkit/pull/49))

- _(hooks)_ A consumer's `args` and `excludes` append to the baseline's, and `lib.mkForce` replaces them. A custom `entry` keeps the baseline's `args`, so move any baseline flag it changed into `args = lib.mkForce [ ... ]`. Drop consumer `args` that repeat a baseline flag, including `eslint`'s and `tsc`'s new ones, since some tools reject a repeated flag. ([#49](https://github.com/hakula139/devkit/pull/49))

- _(hooks)_ An enabled `eslint` or `mypy` runs from the repository's pnpm or uv lockfile, so the custom `package`, `entry`, `files`, and `pass_filenames` that ran it that way can go. mypy checks only the `files` that `[tool.mypy]` names, so list them there. ([#49](https://github.com/hakula139/devkit/pull/49))

- _(hooks)_ `clippy` passes `--locked --all-targets`, so commit `Cargo.lock` or set `hooks.clippy.settings.extraArgs`. ([#49](https://github.com/hakula139/devkit/pull/49))

### Added

- _(hooks)_ `run-hooks [hook-id...]` runs the enabled `pre-commit`, `pre-merge-commit`, and `pre-push` hooks on every tracked file, or only the named hooks, after installing the pnpm and uv lockfiles that `dk.nodeTool` and `dk.uvTool` hooks run from, so `pnpm-workspace.yaml` no longer needs `verifyDepsBeforeRun`. ([#49](https://github.com/hakula139/devkit/pull/49))
- _(hooks)_ `tsc` works with `enable = true` alone, type-checking the project from the pnpm lockfile. Declare pnpm for `eslint` and `tsc` with `devEngines` in `package.json`, matching the major of `dk.nodeToolchain`'s pnpm, which changes only in a devkit major release. ([#49](https://github.com/hakula139/devkit/pull/49))

### Changed

- _(hooks)_ ESLint and clippy fail on warnings, and clippy no longer runs with `--offline`. ([#49](https://github.com/hakula139/devkit/pull/49))
- _(hooks)_ Prettier skips `pnpm-lock.yaml`, so a `.prettierignore` that lists only that file can go. ([#49](https://github.com/hakula139/devkit/pull/49))

[3.0.0]: https://github.com/hakula139/devkit/compare/v2.0.0...v3.0.0

## [2.0.0] - 2026-11-09

### Breaking changes

- _(hooks)_ Prettier and Taplo fall back to devkit's shared configuration when the source root has no `.prettierrc.json` or `.taplo.toml`, and markdownlint-cli2 always loads the shared rules, which a project's `.markdownlint-cli2.jsonc` files override rule by rule. A project whose markdownlint-cli2 configuration loads relative `customRules` or `markdownItPlugins` sets `hooks.markdownlint-cli2.settings.configPath = ".markdownlint-cli2.jsonc"`. ([#33](https://github.com/hakula139/devkit/pull/33))
- _(hooks)_ Baseline flags moved from `args` into `entry`, so a consumer's `args` adds to them and a consumer's `entry` replaces them. ([#45](https://github.com/hakula139/devkit/pull/45))
- Run `scripts/changelog.nu` and `scripts/github.nu` as `nix run github:hakula139/devkit/v2#changelog` and `#github`, which pin their tools in devkit's lock. `github.nu release-notes` is removed. ([#42](https://github.com/hakula139/devkit/pull/42))
- _(hooks)_ `ruff-format` runs its own `package`, so a project that overrides `ruff.package` sets `ruff-format.package` too. ([#34](https://github.com/hakula139/devkit/pull/34))

### Added

- _(hooks)_ `markdownlint-cli2`, `ruff`, `ruff-format`, and `taplo` accept `settings.configPath`, and `""` lets the tool find its own configuration. ([#33](https://github.com/hakula139/devkit/pull/33), [#47](https://github.com/hakula139/devkit/pull/47))
- _(lib)_ `nodeToolchain.nodejs` and `nodeToolchain.pnpm` expose the Node.js and pnpm that `nodeTool` uses. ([#35](https://github.com/hakula139/devkit/pull/35))

### Fixed

- _(hooks)_ The dev shell keeps the consumer's `PYTHONPATH`. ([#37](https://github.com/hakula139/devkit/pull/37))
- _(hooks)_ Ruff hooks also check type stubs and notebooks and apply the project's `exclude` and `extend-exclude` to explicitly passed paths. ([#34](https://github.com/hakula139/devkit/pull/34))
- _(hooks)_ An enabled lychee hook passes the hermetic `nix flake check` on Linux. ([#41](https://github.com/hakula139/devkit/pull/41))
- _(github)_ `ruleset` updates the ruleset named in its configuration, so a custom `--config` no longer overwrites `main` or adds a duplicate on each run. ([#40](https://github.com/hakula139/devkit/pull/40))

[2.0.0]: https://github.com/hakula139/devkit/compare/v1.1.0...v2.0.0

## [1.1.0] - 2026-11-08

### Added

- _(release)_ Generated changelog drafts support optional Highlights and linked `(#123)` pull request references, and group commits with `BREAKING CHANGE` footers under Breaking changes. ([#28](https://github.com/hakula139/devkit/pull/28))

### Fixed

- _(release)_ The shared release workflow validates the tag against the package version before waiting for CI, pinning caches, or publishing. Consumers can call it with one job. ([#31](https://github.com/hakula139/devkit/pull/31))

[1.1.0]: https://github.com/hakula139/devkit/compare/v1.0.0...v1.1.0

## [1.0.0] - 2026-11-08

### Breaking changes

- Composite actions now live under `.github/actions/`. Update `hakula139/devkit/actions/<name>@<ref>` to `hakula139/devkit/.github/actions/<name>@v1` for `setup-nix`, `ci-result`, `tagged-ci`, and `publish-release`. Reusable workflow paths stay under `.github/workflows/`. ([#24](https://github.com/hakula139/devkit/pull/24))
- Consumers explicitly enable language and tool hooks with `enable = true`, including hooks configured through `package` or `devHooks`. Only `check-added-large-files`, `check-merge-conflicts`, `end-of-file-fixer`, and `trim-trailing-whitespace` are enabled by default. ([#20](https://github.com/hakula139/devkit/pull/20))
- The flake no longer exports `packages.default`. Build `nu-check` and `nu-test` through `devkit.lib.mkLib pkgs`. ([#9](https://github.com/hakula139/devkit/pull/9))

### Added

- The `devkit.lib` output provides `systems`, `eachSystem`, `mkLib`, `skillDirectoriesOption`, `skillLinks`, and `skillSource` for shared Nix tooling and skill installation.
- `preCommit` provides a shared check and dev shell from an explicit `src`, supporting flake and classic `shell.nix` consumers. The shell installs configured prek stages when entered from a Git checkout, preserves custom hook paths, and retains hook tools across garbage collection. ([#20](https://github.com/hakula139/devkit/pull/20))
- _(hooks)_ Optional dprint and doctoc hooks format Markdown and maintain marked tables of contents through `###` headings. dprint uses the shared Markdown configuration. ([#13](https://github.com/hakula139/devkit/pull/13), [#16](https://github.com/hakula139/devkit/pull/16))
- Shared formatter configuration uses the source root's `.prettierrc.json` and `.taplo.toml` when present, with tool defaults otherwise. The actionlint package recognizes `concurrency.queue` and `client-id` in `actions/create-github-app-token@v3`. ([#20](https://github.com/hakula139/devkit/pull/20))
- _(nu)_ Nushell tooling includes `nu-check`, the parallel `nu-test` runner, `nuTests`, and `mkNuApplication` with skill packaging. It uses the consumer's Nushell at version 0.116 or later, with devkit's unstable input supplying older package sets.
- _(nu)_ `nu-test` validates test names, reports files that print or exit during discovery as load failures, and installs stubs from directories containing glob characters. Test names may contain letters, digits, spaces, and `,.:-`. ([#6](https://github.com/hakula139/devkit/pull/6), [#10](https://github.com/hakula139/devkit/pull/10), [#14](https://github.com/hakula139/devkit/pull/14))
- `nodeTool` and `uvTool` run repository-pinned commands through `pnpm exec` and `uv run --locked`.
- The four composite actions and the `nix.yml`, `release.yml`, and `nix-cache.yml` workflows share Nix setup, CI gates, package cache pins, and changelog-based releases. Gates retain each job's latest result across reruns, and release notes are passed directly to `gh` so asset globs do not attach a generated notes file. ([#10](https://github.com/hakula139/devkit/pull/10), [#20](https://github.com/hakula139/devkit/pull/20))
- `cliff.toml` drafts release sections from `feat`, `fix`, `perf`, and breaking conventional titles. `scripts/changelog.nu` prepends drafts using local or shared configuration. The release guide covers curated notes, release PRs, publication, and recovery. ([#11](https://github.com/hakula139/devkit/pull/11), [#19](https://github.com/hakula139/devkit/pull/19))
- The shared Renovate preset groups dependency updates and automerges lock maintenance. Its flake manager upgrades major-only devkit references such as `/v1` to `/v2`. ([#6](https://github.com/hakula139/devkit/pull/6))
- _(github)_ `scripts/github.nu` applies repository settings, branch rulesets, shared labels, and release notes. Configuration lives under `.github/settings/`, custom labels are preserved, and repositories can add `area: <component>` labels or supply their own ruleset. ([#12](https://github.com/hakula139/devkit/pull/12), [#17](https://github.com/hakula139/devkit/pull/17), [#21](https://github.com/hakula139/devkit/pull/21), [#26](https://github.com/hakula139/devkit/pull/26))
- Starter EditorConfig, Markdownlint, and Prettier configurations include zsh formatting and consistent property quoting. ([#6](https://github.com/hakula139/devkit/pull/6), [#12](https://github.com/hakula139/devkit/pull/12), [#25](https://github.com/hakula139/devkit/pull/25))

### Changed

- Adoption guides now live under `docs/`, with a short README index linking flake, hooks, Nushell, CI, release, Renovate, and GitHub guidance. ([#23](https://github.com/hakula139/devkit/pull/23))

[1.0.0]: https://github.com/hakula139/devkit/releases/tag/v1.0.0

## [1.0.0-rc.3] - 2026-11-06

### Breaking changes

- The flake no longer exports `packages.default`, the bundle of `nu-check` and `nu-test`. Build both from your own package set with `devkit.lib.mkLib pkgs`. No known consumer uses the output.

### Added

- A `dprint` baseline hook formats Markdown before `markdownlint-cli2` lints it, using its own config, so a repository's `dprint.json` doesn't apply to Markdown. A repository's lock-maintenance PR fails until it adopts dprint's formatting, which `nix develop -c prek run --all-files` applies. Keep `emphasis-style: underscore` in `.markdownlint-cli2.jsonc`, since under the `consistent` default the two hooks rewrite each other's output on any file with intraword emphasis.
- A `doctoc` baseline hook fills a table of contents through `###` headings, without a title line, between `<!-- START doctoc -->` and `<!-- END doctoc -->` markers, and leaves a file without them untouched. A repository can drop its own `doctoc` hook, and one whose TOC was built with other flags fails its lock-maintenance PR until the hook regenerates it. Keep reference-style links out of headings, since doctoc builds their anchors from the raw source.
- `cliff.toml`, a shared git-cliff config that drafts a release's `CHANGELOG.md` section from `feat`, `fix`, `perf`, and `!` PR titles under unbracketed `## 1.2.3 - <date>` headings, as "Cut a release" in `docs/releasing.md` shows. Start `CHANGELOG.md` with the config's `header` exactly, since `--prepend` replaces only an identical header, and delete any trailing compare-link definitions. Until `v1.0.0` creates the `v1` tag, fetch the config from the `v1.0.0-rc.3` tag.
- `docs/github.md` gives the default branch ruleset, release immutability, repository and security settings, and labels, with the `gh` commands that apply them.

### Fixed

- `nu-test` explains the `(load)` failure of a test file that prints to stdout or exits while it loads, where it used to show only the stray output or crash with `Can't convert to record` and leave a scratch directory behind.
- `nu-test` installs a test file's stubs when the file's directory name holds glob characters such as `[1]`.
- `publish-release` passes the release notes to `gh` without writing them to a file, so an `assets` glob that matches `*.md` no longer attaches a `release-notes.md` to the release.

### Changed

- `.markdownlint-cli2.jsonc` no longer disables `first-line-heading`. A repository that switches to the shared PR template in `hakula139/.github` drops the setting along with its own template copy.
- The baseline's `actionlint` rejects `queue` in a `concurrency` section. A repository that uses it adds `'unexpected key "queue" for "concurrency" section'` to its `.github/actionlint.yaml` ignores.
- A releasing repository can delete its `nix-cache.yml` caller, since `docs/releasing.md` now restores a deleted pin locally. An existing caller keeps working.

[1.0.0-rc.3]: https://github.com/hakula139/devkit/compare/v1.0.0-rc.2...v1.0.0-rc.3

## [1.0.0-rc.2] - 2026-11-06

### Changed

- The README tells a consumer to expose the package as `checks.<system>.package`, so `nix.yml`'s `nix flake check` builds it.

### Fixed

- `.markdownlint-cli2.jsonc` is a starting point that disables `first-line-heading`, so a PR template that starts with `## Summary` passes the baseline hook. Copy the setting into a consumer's file.
- `.editorconfig` is a starting point whose shell section now covers `*.zsh` as well as `*.sh`. Copy the section into a consumer's file.
- The Renovate preset's custom manager matches only a flake reference that pins the major tag, such as `github:hakula139/devkit/v1`, and now moves `v1` to `v2` correctly. It leaves a full-version ref such as `v1.0.0-rc.1` unchanged. In rc.1, the same manager broke a major update by rewriting the owner in `hakula139` to `hakula239`.
- The `nu-test` runner rejects a test name that holds characters outside letters, digits, spaces, and `,.:-`, so a `;` in a name can no longer inject a command and an apostrophe no longer breaks the run. Rename any test whose name falls outside that set.

[1.0.0-rc.2]: https://github.com/hakula139/devkit/compare/v1.0.0-rc.1...v1.0.0-rc.2

## [1.0.0-rc.1] - 2026-11-06

### Added

- The `devkit.lib` flake output with `systems`, `eachSystem`, `mkLib`, `skillDirectoriesOption`, `skillLinks`, and `skillSource`.
- `devkit.lib.mkLib pkgs`, which binds the package set for the tools below, all named without a `dk.` prefix.
- `preCommit`, which generates the shared pre-commit hook baseline and the dev shell that installs it.
- The Nushell tooling: `nushell`, the `nu-test` parallel runner, `nu-check`, `nuTests`, and `mkNuApplication`.
- `nodeTool` and `uvTool`, which wrap a command to run through pnpm or `uv run --locked`.
- The `setup-nix`, `ci-result`, `tagged-ci`, and `publish-release` composite actions.
- The `nix.yml`, `release.yml`, and `nix-cache.yml` reusable workflows.
- The Renovate preset in `default.json`.

[1.0.0-rc.1]: https://github.com/hakula139/devkit/releases/tag/v1.0.0-rc.1
