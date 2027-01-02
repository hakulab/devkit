# CI workflow and gate

## Set up CI

This `ci.yml` runs the shared Nix checks and reports their outcome through `CI Result`.

```yaml
# .github/workflows/ci.yml
name: CI

on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: ci-${{ github.event.pull_request.number || github.run_id }}
  cancel-in-progress: true

jobs:
  nix:
    permissions:
      contents: read
      id-token: write
    uses: hakulab/devkit/.github/workflows/nix.yml@v13
    secrets: inherit

  result:
    name: CI Result
    if: ${{ !cancelled() }}
    needs: [nix]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    permissions:
      actions: read

    steps:
      - name: Check results
        uses: hakulab/devkit/.github/actions/ci-result@v13
```

When adding checks, keep these settings on the gate required by the [branch ruleset].

- List every check job in `needs` so the gate waits for every result. A job still running when the gate starts can fail after the gate passes.
- Keep `if: ${{ !cancelled() }}` on the gate, because GitHub can otherwise skip it after an upstream failure and count the required check as passing.

## Configure reusable workflows

| Job                                    | Scope                                                       | Guide                      |
| -------------------------------------- | ----------------------------------------------------------- | -------------------------- |
| [Nix][nix-yml]                         | Flake checks, hooks, and Renovate Nix updates               | [Nix checks], [Nix hashes] |
| [Python][python-yml]                   | Python tests and coverage                                   | [Python]                   |
| [Node][node-yml]                       | Node tests and coverage                                     | [Node]                     |
| [Rust][rust-yml]                       | Clippy, Cargo tests, coverage, docs, dependencies, and MSRV | [Rust]                     |
| [Workers deploy][workers-deploy-yml]   | Default-branch Cloudflare Workers deployment                | [Workers]                  |
| [Workers preview][workers-preview-yml] | Pull request Workers preview and sticky comment             | [Previews]                 |
| [Workers cleanup][workers-cleanup-yml] | Pull request Workers preview cleanup                        | [Previews]                 |
| Project job                            | Project builds, packaging, or native Windows checks         | [Project jobs]             |
| [CI Result]                            | One required status for all check jobs                      | [Set up CI]                |

### Shared permissions and inputs

#### Permissions

`nix.yml`, [`nix-cache.yml`][nix-cache-yml], `python.yml`, `node.yml`, and `rust.yml` inherit caller permissions without narrowing them:

- Grant `contents: read` on private repositories.
- On public repositories, add `id-token: write` for default `niks3` OIDC pushes and pins when `private-repos` is unset (and `niks3-server-url` is also unset on `nix-cache.yml`), and for Codecov OIDC on language workflows when `coverage` is enabled.

#### Shared inputs

| Input           | Workflows                                    | Purpose                                                                                             |
| --------------- | -------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `linux-runner`  | `nix`, `nix-cache`, `python`, `node`, `rust` | Runner label for all Linux jobs, including Nix update and MSRV (default `ubuntu-latest`)            |
| `macos`         | `nix`, `python`, `node`, `rust`              | macOS leg schedule: `never` (default), `non-pr`, or `always`                                        |
| `directory`     | `python`, `node`, Workers workflows          | Project directory relative to the repository root                                                   |
| `dev-shell`     | `python`, `node`, Workers workflows          | Bare flake attribute name for a dedicated toolchain shell                                           |
| `private-repos` | `nix`, `nix-cache`, `python`, `node`, `rust` | Comma- or newline-separated private repo names under the current owner (disables public niks3 OIDC) |

Even with `macos: never`, Linux `nix.yml` runs `nix flake check --all-systems`, so omit packages from systems their `meta.platforms` excludes.

#### Private repositories

- List every private flake input, including transitive ones in `flake.lock`, and every private Git dependency repository in `private-repos` (or in `private_repos` alongside `app_id` and `app_private_key` on [`setup-nix`][setup-nix]).
- Forward `CI_APP_ID` and `CI_APP_PRIVATE_KEY` for a GitHub App with `contents: read` on those repositories, plus `contents: write` on the calling repository when `nix.yml` runs Renovate updates.
- `setup-nix` configures Nix flake access and exposes `private_token`, while [`with-private-git`][with-private-git] scopes read-only Git HTTP credentials to those repositories for hooks in `nix.yml`, `uv sync` in `python.yml`, `pnpm install` in `node.yml`, and `cargo fetch` in `rust.yml`, keeping credentials off disk and out of `$GITHUB_ENV`.
- Custom jobs can compose `setup-nix` and `with-private-git` the same way. See [Cache and pin store paths] for how `private-repos` affects binary-cache pushes.

#### Checkout and disk space

- On GitHub-hosted Linux runners, `nix.yml` and `rust.yml` run [`free-disk-space`][free-disk-space], so supply any [removed preinstalled tools] through Nix.
- On `nix.yml`, `sparse-checkout` uses non-cone patterns (`/*` followed by `!/payload/`). Mirror the exclusions locally to keep large tracked payloads out of the Nix store. Pass `submodules: true` for first-level submodules.
- Shared checkouts discard Git credentials, so authenticated Git steps must supply their own.

### Self-hosted Linux runners

Use [`templates/self-hosted-runner`][self-hosted-runner] to run a local Linux runner backed by a shared `nix-daemon` and `https://cache.hakula.xyz`.

1. Install Docker with Compose (`docker compose`), [Nushell], and an authenticated GitHub CLI (`gh`) with repository admin access. On Apple Silicon macOS with Docker Desktop, enable Rosetta for `x86_64/amd64` emulation or set `RUNNER_PLATFORM=linux/arm64` for native ARM64 runs.
2. Copy the template to a host directory and run `./bootstrap.nu <owner>/<repo> [runner-name] [runner-labels]` (default label: `self-hosted-linux`). The script registers with a transient token that does not persist on disk or in container environment variables. Pass `--re-register` to re-register without removing `nix-store` or `cargo-cache`.
3. Pass the matching label in `with.linux-runner` on supported workflows.

### Cache and pin store paths

`setup-nix` configures `https://cache.hakula.xyz` for public reads across all Nix and language jobs. On public repositories with `id-token: write`, it pushes default-branch builds to `https://niks3.hakula.xyz` via OIDC. Non-public repositories and jobs with `private-repos` (or `private_repos` on `setup-nix`) keep read-only substitution without `niks3` OIDC pushes.

[`nix-cache.yml`][nix-cache-yml] builds `.#default.out` on `x86_64-linux` and `aarch64-darwin` in mutually exclusive modes (see the workflow file for exact input and secret names).

| Mode                       | Condition                                                                       | Behavior                                                                                                          |
| -------------------------- | ------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Default public OIDC        | `niks3-server-url` and `private-repos` unset on a public repository             | Builds, pushes, and pins to `https://niks3.hakula.xyz` via `niks3-pin` using `setup-nix` OIDC (`id-token: write`) |
| Custom static-token server | `niks3-server-url` set (any repository visibility)                              | Builds, pushes, and pins to `niks3-server-url` via `niks3-pin` (requires `NIKS3_AUTH_TOKEN`)                      |
| Build-only fallback        | `niks3-server-url` unset on a non-public repository or with `private-repos` set | Builds `.#default.out` on both platforms without pinning                                                          |

Setting `tailscale-tags` with Tailscale OAuth secrets joins a Tailscale network ephemerally on GitHub-hosted runners with `--accept-dns=false` (and restores DHCP DNS defaults on macOS) so public DNS resolution stays intact, while self-hosted runners skip the step. Because Tailscale DNS is disabled, `niks3-server-url` must resolve through public DNS or use a Tailscale IP, since Tailscale MagicDNS names will not resolve.

To preserve a flake output across cache garbage collection in a custom job, pin it from a checkout that contains it, checking the current branch head first if builds can finish out of order. [`niks3-pin`][niks3-pin] bundles `niks3` on `PATH` with an optional `niks3_bin` override, defaults `server_url` to `https://niks3.hakula.xyz`, and requires exactly one of `auth_token` for a static bearer token or `auth_token_script` for an OIDC token command.

On public repositories without `private_repos`, grant `id-token: write` and pass `setup-nix` outputs to `niks3-pin`.

```yaml
- name: Set up Nix
  id: nix
  uses: hakulab/devkit/.github/actions/setup-nix@v13

- name: Pin critical store paths in niks3
  if: ${{ github.ref == 'refs/heads/main' && github.event.repository.visibility == 'public' }}
  uses: hakulab/devkit/.github/actions/niks3-pin@v13
  with:
    pins: '{"my-tool-main-x86_64-linux": ".#default"}'
    niks3_bin: ${{ steps.nix.outputs.niks3_binary_dir }}/niks3
    auth_token_script: ${{ steps.nix.outputs.niks3_auth_token_script }}
```

## Run Nix checks

Expose each package to build in `nix flake check` under `checks` (for example, `checks.package = self.packages.${system}.default;`), and include the [`preCommit` shell][pre-commit-shell] in `devShells.default` so Linux CI can run hooks.

## Add project jobs

Keep builds, packaging, and native Windows checks in repository-owned jobs, running them in the default dev shell unless they need another toolchain, and list them in `CI Result`'s `needs`.

- Use the check subject as the job ID, and set `name` to `<Subject> Check` with `(${{ matrix.os }})` for an OS matrix.
- Keep tool flags in tool configuration so local runs match CI, leaving only `--locked` and `--frozen-lockfile` on the command line.
- Put a check in `nix flake check` only when it runs offline, needs no build cache, and uses Nix-supplied dependencies without a maintained fixed-output hash (`dk.nuTests` meets these conditions for [Nushell tests]). Keep published packages in `checks` when Renovate [refreshes their hashes][Renovate hash refreshes] so stale hashes fail before merge.

## Refresh Nix hashes

Pass `secrets: inherit` on [`nix.yml`][nix-yml] with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` configured to refresh `flake.lock` and optional fixed-output package hashes on same-repository Renovate pull requests before Nix checks run. Omit `update-packages` when only `flake.lock` needs refreshing, or pass whitespace- or newline-separated bare flake package attribute names.

The update job skips non-Renovate pull requests, fork pull requests, and branches whose `HEAD` already matches the bot identity, and fails fast on same-repository Renovate pull requests if `secrets: inherit` or the App secrets are missing. Pushing with the App token re-triggers `pull_request` CI. See [Renovate hash refreshes] for `gitIgnoredAuthors`.

## Language jobs

Call a language workflow for checks that `nix.yml` does not cover, using the [shared permissions and inputs], and add it to `CI Result`'s `needs`. For custom native cold-build jobs, keep the full default job timeout, pass `--print-build-logs` on first dev-shell entry, and build the Rust dev shell before restoring the Cargo cache.

### Python

[`python.yml`][python-yml] runs `uv run --locked pytest` and uploads `coverage.xml` on public repositories when `coverage` is enabled.

- **Setup**: Configure the [uv interpreter], add `pytest-cov` to `dev`, and set `source` in `pyproject.toml` so `--cov` covers unimported modules and excludes unrelated `PYTHONPATH` packages. Add `pythonpath = ["src"]` only for an uninstalled `src` layout.
- **Nix**: Add `pytest-cov-stub` to `nativeCheckInputs` when `pytestCheckHook` runs tests in Nix.
- **Builds**: For a PyPI package with no Nix build check, add a project job running `nix develop -c uv build`.

```toml
# pyproject.toml
[tool.coverage.run]
source = ["<package>"]

[tool.pytest]
minversion = "9.0"
addopts = ["--quiet", "--cov", "--cov-report=term", "--cov-report=xml"]
strict = true
testpaths = ["tests"]
```

### Node

[`node.yml`][node-yml] runs `pnpm install --frozen-lockfile` and `pnpm test`, uploading `coverage/lcov.info` on public repositories when `coverage` is enabled.

- **Setup**: For Vitest coverage, add `@vitest/coverage-v8` to `devDependencies` and enable `lcov` in `vitest.config.ts`.
- **Builds**: When the package defines a `build` script, add a project job running `nix develop -c pnpm build` (plus a dry-run pack or publish step for published packages), uploading build output only when a later job consumes it.

```ts
// vitest.config.ts
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    coverage: {
      enabled: true,
      reporter: ['text', 'lcov'],
    },
  },
});
```

### Rust

[`rust.yml`][rust-yml] runs `cargo clippy`, tests, coverage, Linux `cargo doc` and `cargo deny check` (when `deny.toml` exists), and optional `all_features` or `msrv` checks.

- **Setup**: Include `clippy` and `llvm-tools-preview` in `rust-toolchain.toml`, and provide `cargo-llvm-cov`, `cargo-deny`, and `devShells.msrv` in `flake.nix`.
- **Warnings**: `rust.yml` does not pass `-D warnings`. Set lint levels in `Cargo.toml` `[lints]`, and deny warnings in `.cargo/config.toml` on Cargo 1.97+ to keep the build cache valid, or in `Cargo.toml` `[lints]` on earlier toolchains.
- **Coverage**: Pass `coverage: false` for workspaces with no library target, because coverage mode runs `cargo test --locked --doc` alongside `cargo llvm-cov`.

```toml
# .cargo/config.toml
[build]
warnings = "deny"
```

```toml
# rust-toolchain.toml
[toolchain]
components = ["clippy", "llvm-tools-preview", "rustfmt"]
```

```nix
# flake.nix
let
  rustBin = rust-overlay.lib.mkRustBin { } pkgs;
  rustToolchain = rustBin.fromRustupToolchainFile ./rust-toolchain.toml;
  rustVersion = (lib.importTOML ./Cargo.toml).workspace.package.rust-version;
in
{
  devShells.default = pkgs.mkShell {
    packages = [
      rustToolchain
      pkgs.cargo-deny
      pkgs.cargo-llvm-cov
    ];
    inputsFrom = [ preCommit ];
  };

  devShells.msrv = pkgs.mkShell {
    packages = [ rustBin.stable.${lib.versions.pad 3 rustVersion}.minimal ];
  };
}
```

### Coverage

- Pass `coverage: false` and omit coverage configuration when the repository does not use Codecov.
- Codecov reports its own status checks, so an outage leaves `CI Result` passing. Fork pull requests upload without an OIDC token.
- Put path filters under `ignore` in `codecov.yml`. Because each matrix leg uploads its own report, set `after_n_builds: 2` only with `macos: always`, and omit it with `macos: non-pr`.

```yaml
# codecov.yml
codecov:
  notify:
    after_n_builds: 2
```

## Deploy a Cloudflare Worker

Call [`workers-deploy.yml`][workers-deploy-yml] on default-branch pushes or manual dispatches with `id-token: write`, `CLOUDFLARE_API_TOKEN`, and optional `CLOUDFLARE_ACCOUNT_ID` when Wrangler's configuration omits `account_id`. Keep Worker-specific Wrangler flags in the package's `deploy` script (see the workflow file for optional inputs).

For custom build or deployment policies calling the [`workers` action][workers-action] directly, follow these caller requirements.

- Check out `${{ github.sha }}` and set up Nix.
- Install dependencies with `install: 'true'` or a prior frozen `pnpm install`, and download any commit artifact before deploying.
- Set `CLOUDFLARE_API_TOKEN`, plus `CLOUDFLARE_ACCOUNT_ID` if Wrangler omits `account_id`.
- Restrict jobs to deployable branches and serialize runs with a per-Worker, per-environment `queue: max` concurrency group.

### Deploy and clean up pull request previews

Call [`workers-preview.yml`][workers-preview-yml] from a `pull_request` workflow and [`workers-cleanup.yml`][workers-cleanup-yml] from a separate `pull_request: closed` workflow (see both workflows for optional inputs).

```yaml
# .github/workflows/workers-cleanup.yml
name: Workers Preview Cleanup

on:
  pull_request:
    types: [closed]

permissions:
  contents: read
  pull-requests: write

jobs:
  cleanup:
    uses: hakulab/devkit/.github/workflows/workers-cleanup.yml@v13
    secrets:
      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

Follow these caller contracts for previews and cleanup.

- Grant `pull-requests: write` on both workflows and pass `CLOUDFLARE_API_TOKEN` (plus `CLOUDFLARE_ACCOUNT_ID` if Wrangler omits `account_id`).
- Omit workflow-level `cancel-in-progress: true` so in-flight preview deployments and cleanups can finish.
- Cleanup updates an existing sticky preview comment in place and never creates a new one. On unmerged closures, it checks out the pull request merge commit.
- GitHub Actions does not fire `pull_request: closed` when a pull request closes with merge conflicts, so delete orphaned previews manually with `wrangler preview delete --name pr-<number>`.
- When calling the [`workers` action][workers-action] directly for previews or cleanup, restrict both jobs to same-repository, non-Dependabot pull requests with a shared per-PR `queue: max` concurrency group, and gate comments and GitHub deployment updates on `applied == 'true'`.

[branch ruleset]: github.md#apply-the-branch-ruleset
[Cache and pin store paths]: #cache-and-pin-store-paths
[CI Result]: ../.github/actions/ci-result/action.yml
[free-disk-space]: ../.github/actions/free-disk-space/action.yml
[niks3-pin]: ../.github/actions/niks3-pin/action.yml
[Nix checks]: #run-nix-checks
[Nix hashes]: #refresh-nix-hashes
[nix-cache-yml]: ../.github/workflows/nix-cache.yml
[nix-yml]: ../.github/workflows/nix.yml
[Node]: #node
[node-yml]: ../.github/workflows/node.yml
[Nushell]: https://www.nushell.sh/
[Nushell tests]: nu-test.md
[pre-commit-shell]: hooks.md#set-up-the-dev-shell
[Previews]: #deploy-and-clean-up-pull-request-previews
[Project jobs]: #add-project-jobs
[Python]: #python
[python-yml]: ../.github/workflows/python.yml
[removed preinstalled tools]: ../.github/actions/free-disk-space/free-disk-space.sh
[Renovate hash refreshes]: renovate.md#refresh-nix-dependency-hashes
[Rust]: #rust
[rust-yml]: ../.github/workflows/rust.yml
[self-hosted-runner]: ../templates/self-hosted-runner/
[Set up CI]: #set-up-ci
[setup-nix]: ../.github/actions/setup-nix/action.yml
[shared permissions and inputs]: #shared-permissions-and-inputs
[uv interpreter]: hooks.md#declare-uv
[with-private-git]: ../.github/actions/with-private-git/action.yml
[Workers]: #deploy-a-cloudflare-worker
[workers-action]: ../.github/actions/workers/action.yml
[workers-cleanup-yml]: ../.github/workflows/workers-cleanup.yml
[workers-deploy-yml]: ../.github/workflows/workers-deploy.yml
[workers-preview-yml]: ../.github/workflows/workers-preview.yml
