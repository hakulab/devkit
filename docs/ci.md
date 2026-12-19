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
    uses: hakulab/devkit/.github/workflows/nix.yml@v8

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
        uses: hakulab/devkit/.github/actions/ci-result@v8
```

When adding checks, keep both of these settings on the gate required by the [branch ruleset](github.md#apply-the-branch-ruleset).

- List every check job in its `needs` so the gate waits for each result. A job still running when the gate starts can fail after the gate has passed.
- Keep `if: ${{ !cancelled() }}` on the gate, since GitHub can otherwise skip it after an upstream failure and count the required check as passing.

## Configure reusable workflows

| Job                                                         | What belongs here                                         | Caller configuration                                                                                                                                  |
| ----------------------------------------------------------- | --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Nix](../.github/workflows/nix.yml)                         | Flake checks and shared hooks                             | Grant `id-token: write` (or pass `niks3: false` for zero-OIDC runs), expose packages under `checks`, and include `preCommit` in the default dev shell |
| [Nix Update](../.github/workflows/nix-update.yml)           | Automated Nix fixed-output hash refresh on dependency PRs | Pass `APP_ID` / `APP_PRIVATE_KEY` or `TOKEN` ([Nix hashes](#refresh-nix-hashes))                                                                      |
| [Python](../.github/workflows/python.yml)                   | Python tests and coverage                                 | Configure pytest in `pyproject.toml`                                                                                                                  |
| [Node](../.github/workflows/node.yml)                       | Node tests and coverage                                   | Define the package's `test` script                                                                                                                    |
| [Rust](../.github/workflows/rust.yml)                       | Cargo tests, coverage, docs, dependency, and MSRV checks  | Pass `doc: true`, `deny: true`, `msrv: true`, or `all_features: true` to enable checks, and `niks3: false` / `coverage: false` for zero-OIDC runs     |
| [Workers deploy](../.github/workflows/workers-deploy.yml)   | Default-branch Cloudflare Workers deployment              | Grant `id-token: write`, define `deploy`, and pass `CLOUDFLARE_API_TOKEN` ([Workers](#deploy-a-cloudflare-worker))                                    |
| [Workers preview](../.github/workflows/workers-preview.yml) | Pull request Workers preview deployment and comment       | Grant `pull-requests: write` and pass `CLOUDFLARE_API_TOKEN` ([Previews](#deploy-and-clean-up-pull-request-previews))                                 |
| [Workers cleanup](../.github/workflows/workers-cleanup.yml) | Pull request Workers preview cleanup and comment          | Call on `pull_request: closed` with `pull-requests: write` ([Previews](#deploy-and-clean-up-pull-request-previews))                                   |
| [Project job](#add-project-jobs)                            | Project builds, packaging, or native Windows checks       | Use the project toolchain and upload artifacts a later job consumes                                                                                   |
| [CI Result](../.github/actions/ci-result/action.yml)        | One required status for all check jobs                    | Keep the job name `CI Result` and grant `actions: read`                                                                                               |

### Choose platforms

The Nix and language workflows accept a `macos` mode controlling when the macOS leg runs. Nix and Rust default to `non-pr`, while Python and Node default to `never`.

- `always`: run the macOS leg on every event.
- `non-pr`: run the macOS leg on non-PR events.
- `never`: run Linux only.

Even when the macOS leg does not run, the Linux Nix job evaluates every system's outputs with `nix flake check --all-systems`, so leave a package out of each system its `meta.platforms` excludes.

### Check out source

Use `sparse-checkout` to keep a large tracked payload out of CI's Nix store, and apply the same exclusions in local checkouts where the payload must stay out of the world-readable store. Patterns use non-cone mode, so `/*` followed by `!/payload/` excludes that directory.

Pass `submodules: true` if the build needs first-level submodules. Shared checkouts discard Git credentials, so later steps that perform authenticated Git operations must supply their own.

### Cache builds

`setup-nix` configures the self-hosted `niks3` binary cache at `https://cache.hakula.xyz`, which all Nix and language jobs read publicly. It pushes default-branch builds to `https://niks3.hakula.xyz` using GitHub OIDC when the calling job grants `id-token: write`. Pass `niks3: false` to skip `niks3` pushes while keeping read-only substitution from `https://cache.hakula.xyz`. As a safeguard, `setup-nix` also skips `niks3` automatically when a private repository targets the public `niks3.hakula.xyz` host, regardless of trailing slash, default port, or letter case, though private repositories should still pass `niks3: false` explicitly so the intent stays clear across events such as `schedule`.

During private releases through `nix-cache.yml` (called directly or via `release.yml`), `nix-cache.yml` still builds `.#default.out` on both platforms while skipping public pinning so releases succeed without pushing to `https://cache.hakula.xyz`. To push or pin to a private `niks3` cache from a private repository, pass the private server URL to `setup-nix` via `niks3_server_url` and pass the matching `server_url` to `niks3-pin`.

`nix.yml` and `rust.yml` omit workflow-level `permissions` and inherit the calling job's permissions, so a zero-OIDC caller can grant only `contents: read` and pass `niks3: false` (along with `coverage: false` on `rust.yml`). Because they do not narrow inherited permissions, declare explicit minimal `permissions` on the caller workflow or job. `python.yml`, `node.yml`, `workers-deploy.yml`, `nix-cache.yml`, and `release.yml` declare `id-token: write`, so callers must grant that permission.

```yaml
permissions:
  contents: read

jobs:
  nix:
    uses: hakulab/devkit/.github/workflows/nix.yml@v8
    with:
      niks3: false

  rust:
    uses: hakulab/devkit/.github/workflows/rust.yml@v8
    with:
      coverage: false
      deny: true
      doc: true
      niks3: false
```

### Pin store paths

To preserve a flake output through cache garbage collection, pin it from a checkout that contains it. If builds can finish out of order, check the current branch head before pinning so an older run cannot replace a newer pin.

To pin outputs in `niks3`, grant `id-token: write` on the job, give the `setup-nix` step an `id`, and pass `steps.<id>.outputs.niks3_binary_dir` and `steps.<id>.outputs.niks3_auth_token_script` to `niks3-pin`.

```yaml
- name: Set up Nix
  id: nix
  uses: hakulab/devkit/.github/actions/setup-nix@v8

- name: Pin critical store paths in niks3
  if: github.ref == 'refs/heads/main'
  uses: hakulab/devkit/.github/actions/niks3-pin@v8
  with:
    pins: '{"my-tool-main-x86_64-linux": ".#default"}'
    niks3_bin: ${{ steps.nix.outputs.niks3_binary_dir }}/niks3
    auth_token_script: ${{ steps.nix.outputs.niks3_auth_token_script }}
```

Set `server_url` to override the default `https://niks3.hakula.xyz`. When overriding the server for a private cache, pass the same URL to both `setup-nix` (`niks3_server_url`) and `niks3-pin` (`server_url`). See the [`niks3-pin` inputs](../.github/actions/niks3-pin/action.yml).

## Run Nix checks

To build a package in CI with `nix flake check`, expose it as a check.

```nix
checks.package = self.packages.${system}.default;
```

Include the [`preCommit` shell](hooks.md#set-up-the-dev-shell) in `devShells.default` so the Linux job can run the hooks.

## Add project jobs

Keep builds, packaging, and other project-specific steps in the repository's own jobs. Run them in the default dev shell unless they need another toolchain, and name each job for the check it performs.

- Use the subject of the check as the job ID.
- For the displayed `name`, follow the subject with `Check` and append `(${{ matrix.os }})` for an OS matrix.

Keep tool flags in the tool's configuration so contributors and CI can use the same command, with `--locked` and `--frozen-lockfile` on the command line. If the project supports Windows, add a native Windows job to `CI Result`'s `needs` because those runners cannot run Nix.

A check belongs in `nix flake check` only when it runs offline, uses dependencies that Nix supplies without a hash to maintain, and needs no build cache. A language build in the sandbox starts without its usual build cache, and if Renovate changes the fetched dependencies, their fixed-output hash needs updating. `dk.nuTests` meets these conditions for the [Nushell tests](nu-test.md), so Nushell needs no language job.

Keep a published package in `checks` when Renovate maintains its fixed-output hash. The check catches stale hashes, so [refresh the hash on the Renovate pull request](renovate.md#refresh-nix-dependency-hashes) before merging.

## Refresh Nix hashes

Call [`nix-update.yml`](../.github/workflows/nix-update.yml) from a `pull_request` workflow to refresh fixed-output derivation hashes (`fetchPnpmDeps`, `vendorHash`, `npmDepsHash`, `cargoHash`) on same-repository dependency pull requests. Pass a GitHub App's `APP_ID` and `APP_PRIVATE_KEY` (preferred) or a fine-grained `TOKEN` with `contents: write` so pushed commits re-trigger `pull_request` CI.

```yaml
# .github/workflows/nix-update.yml
name: Nix Update

on:
  pull_request:
    types: [opened, synchronize, reopened]

permissions:
  contents: read

jobs:
  nix-update:
    uses: hakulab/devkit/.github/workflows/nix-update.yml@v8
    with:
      packages: default
    secrets:
      APP_ID: ${{ secrets.NIX_UPDATE_APP_ID }}
      APP_PRIVATE_KEY: ${{ secrets.NIX_UPDATE_APP_PRIVATE_KEY }}
```

The workflow skips pull requests from forks, pull requests whose author is not in `authors` (default `renovate[bot]`), and branches whose `HEAD` commit author email already matches the bot identity. It stages only tracked modifications and exits cleanly when no hashes changed. See [`nix-update.yml`](../.github/workflows/nix-update.yml) for all inputs and [Renovate hash refreshes](renovate.md#refresh-nix-dependency-hashes) for `gitIgnoredAuthors` configuration.

## Language jobs

Use a language job for checks that the Nix job does not already cover, and list it in `CI Result`'s `needs`. `python.yml` and `node.yml` declare `id-token: write` even with `coverage: false`, so their calling jobs must grant that permission for `niks3` cache pushes and Codecov OIDC. `rust.yml` inherits the calling job's permissions and needs `id-token: write` only when `niks3` or `coverage` is enabled. Use the same call pattern for Node and Rust.

Give native cold builds the full default GitHub job timeout and pass `--print-build-logs` the first time a job enters a dev shell. For Rust, build the shell before restoring the Cargo cache so progress stays visible during toolchain discovery.

### Python

```yaml
python:
  permissions:
    contents: read
    id-token: write
  uses: hakulab/devkit/.github/workflows/python.yml@v8
```

Configure the [uv interpreter](hooks.md#declare-uv) and pytest in `pyproject.toml`. To upload coverage, add `pytest-cov` to the `dev` group and name the measured package in `source`, because a bare `--cov` can miss modules that no test imports and include unrelated packages on `PYTHONPATH`.

```toml
[tool.coverage.run]
source = ["<package>"]

[tool.pytest]
minversion = "9.0"
addopts = ["--quiet", "--cov", "--cov-report=term", "--cov-report=xml"]
strict = true
testpaths = ["tests"]
```

Add `pythonpath = ["src"]` only for a `src` layout that uv does not install as a package. When a Nix package runs the tests through `pytestCheckHook`, list `pytest-cov-stub` in `nativeCheckInputs` so the `--cov` flags don't fail its build. For a PyPI package that no Nix check builds, add a job running `nix develop -c uv build`.

### Node

Define the `test` script in `package.json` and, if you upload Vitest coverage, add `@vitest/coverage-v8` to `devDependencies` and enable the `lcov` reporter in `vitest.config.ts`.

```ts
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

If the repository has a `build` script, add a job that runs `nix develop -c pnpm build`. For a published package, include a dry-run publish or pack step. Upload the output only if a later job consumes it.

### Rust

On Cargo 1.97 or later, set the warning policy in `.cargo/config.toml` so rustc, clippy, and rustdoc can deny warnings without invalidating the build cache.

```toml
[build]
warnings = "deny"
```

For `cargo llvm-cov`, add LLVM's tools to the toolchain pinned in `rust-toolchain.toml`.

```toml
[toolchain]
components = ["clippy", "llvm-tools-preview", "rustfmt"]
```

Add `cargo-llvm-cov` to the default dev shell, and add `cargo-deny` as well when enabling `deny: true`. For the `msrv` shell, derive the rust-overlay toolchain from the workspace's `rust-version` so you only need to maintain the MSRV in one place.

```nix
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
    inputsFrom = [
      preCommit
    ];
  };

  devShells.msrv = pkgs.mkShell {
    packages = [
      rustBin.stable.${lib.versions.pad 3 rustVersion}.minimal
    ];
  };
}
```

Because `cargo llvm-cov` skips doc tests, the coverage job runs them separately with `cargo test --locked --doc`. Pass `coverage: false` for a workspace without a library target, where that command would fail.

Optional Linux checks are enabled through workflow inputs and inherit `--all-features` when `all_features: true`.

- `doc: true`: runs `cargo doc --locked --no-deps --workspace` and respects `[build] warnings = "deny"` in `.cargo/config.toml`.
- `deny: true`: runs `cargo deny --locked --workspace check`, requiring `pkgs.cargo-deny` in `devShells.default`. A `deny.toml` file is recommended for project-specific policies, while `cargo-deny` falls back to its built-in defaults when `deny.toml` is absent.

### Coverage

If the repository does not use Codecov, pass `coverage: false` and omit the coverage settings. Codecov gates coverage through its own status checks, so an outage leaves `CI Result` passing. Pull requests from forks upload without an OIDC token because they do not receive one.

Put path filters in `codecov.yml` under `ignore`. Each matrix leg uploads its own report, so set `after_n_builds: 2` when both Linux and macOS run on pull requests (`macos: always`). With `macos: non-pr`, pull requests send one report while pushes send two, so omit `after_n_builds: 2`.

```yaml
codecov:
  notify:
    after_n_builds: 2
```

## Deploy a Cloudflare Worker

A Worker with a `deploy` package script can call [`workers-deploy.yml`](../.github/workflows/workers-deploy.yml) on a default-branch push or manual dispatch. Keep Worker-specific Wrangler flags in that script, pass `CLOUDFLARE_API_TOKEN`, and pass `CLOUDFLARE_ACCOUNT_ID` when Wrangler's configuration omits `account_id`.

```yaml
deploy:
  permissions:
    contents: read
    id-token: write
  uses: hakulab/devkit/.github/workflows/workers-deploy.yml@v8
  secrets:
    CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
    CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

See [`workers-deploy.yml`](../.github/workflows/workers-deploy.yml) for optional inputs.

For a project with its own build or deployment policy, prepare the job before calling the [`workers` action](../.github/actions/workers/action.yml).

1. Check out `${{ github.sha }}` and set up Nix, which the action uses to supply its own Nushell.
2. Pass `install: 'true'` to the action or run `nix develop -c pnpm install --frozen-lockfile` beforehand, and download the artifact built for that commit if the job deploys one.
3. Set `CLOUDFLARE_API_TOKEN` on the Workers step, plus `CLOUDFLARE_ACCOUNT_ID` if Wrangler's configuration omits it.

```yaml
- name: Deploy
  uses: hakulab/devkit/.github/actions/workers@v8
  with:
    directory: web
    wrangler-environment: production
    d1-database: DB
  env:
    CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
```

Restrict branch jobs to the branches allowed to deploy and use one concurrency group with `queue: max` for each Worker and environment. Once the job reaches the front of the queue, the action checks that the branch still points to the event commit. It then applies any configured remote D1 migrations before running the package's `deploy` script with the selected Wrangler environment.

### Deploy and clean up pull request previews

Call [`workers-preview.yml`](../.github/workflows/workers-preview.yml) from a `pull_request` workflow to deploy a preview and maintain a sticky PR comment, passing `CLOUDFLARE_API_TOKEN` and optionally `CLOUDFLARE_ACCOUNT_ID`.

```yaml
preview:
  permissions:
    contents: read
    pull-requests: write
  uses: hakulab/devkit/.github/workflows/workers-preview.yml@v8
  secrets:
    CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
    CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

Call [`workers-cleanup.yml`](../.github/workflows/workers-cleanup.yml) from a separate workflow on `pull_request: closed` to delete the preview and update the existing preview comment in place when the pull request closes. The workflow never creates a new comment if no matching comment exists.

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
    uses: hakulab/devkit/.github/workflows/workers-cleanup.yml@v8
    secrets:
      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

The preview and cleanup workflows require these caller settings.

- Omit workflow-level `cancel-in-progress: true` so a running preview deployment or cleanup can finish.
- Grant `pull-requests: write` on the calling workflow or job for both `workers-preview.yml` and `workers-cleanup.yml`.

GitHub Actions does not trigger `pull_request: closed` when a pull request closes with merge conflicts, so orphaned previews must be removed manually with `wrangler preview delete --name pr-<number>`. On unmerged closures, the workflow checks out the pull request merge commit rather than the base branch.

See [`workers-preview.yml`](../.github/workflows/workers-preview.yml), [`workers-cleanup.yml`](../.github/workflows/workers-cleanup.yml), and the [`workers` action](../.github/actions/workers/action.yml) for inputs, outputs, and custom job setup.

When calling the `workers` action directly for previews or cleanup, restrict both jobs to same-repo, non-Dependabot pull requests with a shared per-PR `queue: max` concurrency group. Gate comments and GitHub deployment updates on `applied == 'true'`, since GitHub can record a successful environment job even when it skipped the Cloudflare operation.
