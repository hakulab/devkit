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
    uses: hakulab/devkit/.github/workflows/nix.yml@v12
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
        uses: hakulab/devkit/.github/actions/ci-result@v12
```

When adding checks, keep both of these settings on the gate required by the [branch ruleset](github.md#apply-the-branch-ruleset).

- List every check job in its `needs` so the gate waits for each result. A job still running when the gate starts can fail after the gate has passed.
- Keep `if: ${{ !cancelled() }}` on the gate, since GitHub can otherwise skip it after an upstream failure and count the required check as passing.

## Configure reusable workflows

| Job                                                         | What belongs here                                        | Caller configuration                                                                                                                                                                             |
| ----------------------------------------------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [Nix](../.github/workflows/nix.yml)                         | Flake checks, shared hooks, and Renovate Nix updates     | Grant `id-token: write` on public repositories, expose packages under `checks`, include `preCommit` in the default dev shell, and pass `secrets: inherit` for [Nix updates](#refresh-nix-hashes) |
| [Python](../.github/workflows/python.yml)                   | Python tests and coverage                                | Grant `id-token: write` on public repositories, configure pytest in `pyproject.toml`, and set `directory` or `dev-shell` for a subdirectory project                                              |
| [Node](../.github/workflows/node.yml)                       | Node tests and coverage                                  | Grant `id-token: write` on public repositories, define the package's `test` script, and set `directory` or `dev-shell` for a subdirectory package                                                |
| [Rust](../.github/workflows/rust.yml)                       | Cargo tests, coverage, docs, dependency, and MSRV checks | Grant `id-token: write` on public repositories, add `deny.toml` for `cargo-deny`, and pass `msrv: true`, `all_features: true`, or `coverage: false`                                              |
| [Workers deploy](../.github/workflows/workers-deploy.yml)   | Default-branch Cloudflare Workers deployment             | Grant `id-token: write`, define `deploy`, and pass `CLOUDFLARE_API_TOKEN` ([Workers](#deploy-a-cloudflare-worker))                                                                               |
| [Workers preview](../.github/workflows/workers-preview.yml) | Pull request Workers preview deployment and comment      | Grant `pull-requests: write` and pass `CLOUDFLARE_API_TOKEN` ([Previews](#deploy-and-clean-up-pull-request-previews))                                                                            |
| [Workers cleanup](../.github/workflows/workers-cleanup.yml) | Pull request Workers preview cleanup and comment         | Call on `pull_request: closed` with `pull-requests: write` ([Previews](#deploy-and-clean-up-pull-request-previews))                                                                              |
| [Project job](#add-project-jobs)                            | Project builds, packaging, or native Windows checks      | Use the project toolchain and upload artifacts a later job consumes                                                                                                                              |
| [CI Result](../.github/actions/ci-result/action.yml)        | One required status for all check jobs                   | Keep the job name `CI Result` and grant `actions: read`                                                                                                                                          |

### Choose platforms

The Nix and language workflows accept a `macos` mode controlling when the macOS leg runs. All of them default to `never`, so callers opt in with `macos: non-pr` or `macos: always`.

- `always`: run the macOS leg on every event.
- `non-pr`: run the macOS leg on non-PR events.
- `never`: run Linux only.

Even when the macOS leg does not run, the Linux Nix job evaluates every system's outputs with `nix flake check --all-systems`, so leave a package out of each system its `meta.platforms` excludes.

On the Nix and language workflows, pass `linux-runner` to override the default `ubuntu-latest` runner label for Linux jobs (including the Nix update and MSRV jobs).

### Self-hosted Linux runners

Use the Docker Compose template in [`templates/self-hosted-runner`](../templates/self-hosted-runner/) to run a local Linux runner backed by a shared `nix-daemon` and the `https://cache.hakula.xyz` substituter.

1. Install Docker with Compose (`docker compose`), [Nushell](https://www.nushell.sh/), and an authenticated GitHub CLI (`gh`) with repository admin access. On Apple Silicon macOS with Docker Desktop, enable Rosetta for `x86_64/amd64` emulation so the default `linux/amd64` images run near native speed, or set `RUNNER_PLATFORM=linux/arm64` for native ARM64 runs.

2. Copy [`templates/self-hosted-runner`](../templates/self-hosted-runner/) to a host directory and run `./bootstrap.nu <owner>/<repo> [runner-name] [runner-labels]` (default label: `self-hosted-linux`). The script mints a transient registration token, builds and starts `nix-daemon` and the runner, and recreates the runner without `RUNNER_TOKEN` so no token persists on disk or in container environment variables. Pass `--re-register` to clear existing registration files in `runner-data` and register again without removing `nix-store` or `cargo-cache`.

3. Pass the matching label to `linux-runner` on supported workflows.

   ```yaml
   nix:
     permissions:
       contents: read
     uses: hakulab/devkit/.github/workflows/nix.yml@v12
     with:
       linux-runner: self-hosted-linux
   ```

### Free disk space

On GitHub-hosted Linux runners, `nix.yml` and `rust.yml` (including the MSRV job) run the [`free-disk-space` action](../.github/actions/free-disk-space/action.yml) before `setup-nix`. If your build needs any of the [preinstalled tools the action removes](../.github/actions/free-disk-space/free-disk-space.sh), supply them through Nix.

### Check out source

On `nix.yml`, use `sparse-checkout` to keep a large tracked payload out of CI's Nix store, and apply the same exclusions in local checkouts where the payload must stay out of the world-readable store. Patterns use non-cone mode, so `/*` followed by `!/payload/` excludes that directory.

Pass `submodules: true` on `nix.yml` if the build needs first-level submodules. Shared checkouts discard Git credentials, so later steps that perform authenticated Git operations must supply their own.

### Cache builds

`setup-nix` configures the self-hosted `niks3` binary cache at `https://cache.hakula.xyz`, which all Nix and language jobs read publicly. On public repositories, it pushes default-branch builds to `https://niks3.hakula.xyz` using GitHub OIDC when the calling job grants `id-token: write`. On non-public repositories, `setup-nix` skips `niks3` while keeping read-only substitution, and `nix-cache.yml` builds `.#default.out` on both platforms without pinning.

`nix.yml`, `nix-cache.yml`, `node.yml`, `python.yml`, and `rust.yml` inherit caller permissions, so private repositories need only `contents: read` while public repositories also grant `id-token: write` for `niks3` and Codecov OIDC. Keep caller permissions minimal because these workflows do not narrow them.

### Pin store paths

To preserve a flake output through cache garbage collection, pin it from a checkout that contains it. If builds can finish out of order, check the current branch head before pinning so an older run cannot replace a newer pin.

To pin outputs in `niks3` on a public repository, grant `id-token: write` on the job, give the `setup-nix` step an `id`, and pass `steps.<id>.outputs.niks3_binary_dir` and `steps.<id>.outputs.niks3_auth_token_script` to `niks3-pin`.

```yaml
- name: Set up Nix
  id: nix
  uses: hakulab/devkit/.github/actions/setup-nix@v12

- name: Pin critical store paths in niks3
  if: ${{ github.ref == 'refs/heads/main' && github.event.repository.visibility == 'public' }}
  uses: hakulab/devkit/.github/actions/niks3-pin@v12
  with:
    pins: '{"my-tool-main-x86_64-linux": ".#default"}'
    niks3_bin: ${{ steps.nix.outputs.niks3_binary_dir }}/niks3
    auth_token_script: ${{ steps.nix.outputs.niks3_auth_token_script }}
```

See the [`niks3-pin` inputs](../.github/actions/niks3-pin/action.yml).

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

In shell `run:` steps that invoke a tool through `nix develop`, keep single-token commands (such as `true` or `run-hooks`) on one line, and break multi-token commands onto the next line indented by two spaces after `nix develop [shell] [--print-build-logs] -c \` so the Nix wrapper and tool invocation stay visually distinct.

```yaml
- name: Run checks
  run: |
    nix develop --print-build-logs -c \
      my-tool --locked
```

A check belongs in `nix flake check` only when it runs offline, uses dependencies that Nix supplies without a hash to maintain, and needs no build cache. A language build in the sandbox starts without its usual build cache, and if Renovate changes the fetched dependencies, their fixed-output hash needs updating. `dk.nuTests` meets these conditions for the [Nushell tests](nu-test.md), so Nushell needs no language job.

Keep a published package in `checks` when Renovate maintains its fixed-output hash. The check catches stale hashes, so [refresh the hash on the Renovate pull request](renovate.md#refresh-nix-dependency-hashes) before merging.

## Refresh Nix hashes

Pass `secrets: inherit` on the [`nix.yml`](../.github/workflows/nix.yml) job with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` configured in repository or organization secrets to refresh `flake.lock` and fixed-output derivation hashes on same-repository Renovate pull requests before running Nix checks. Pushing with a GitHub App token re-triggers `pull_request` CI.

```yaml
nix:
  permissions:
    contents: read
    id-token: write
  uses: hakulab/devkit/.github/workflows/nix.yml@v12
  with:
    update-packages: default
  secrets: inherit
```

The update job runs `nix flake lock` whenever `flake.nix` is present so `flake.lock` follows changes in `flake.nix` without updating unrelated inputs. Omit `update-packages` when only `flake.lock` needs refreshing, or pass whitespace- or newline-separated flake package attribute names without `.#` to also refresh fixed-output package hashes.

It skips non-Renovate pull requests, fork pull requests, and branches whose `HEAD` commit already matches the bot identity, committing only tracked changes. Same-repository Renovate pull requests expect `secrets: inherit` with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` configured, so omitting them fails the update job fast. See [Renovate hash refreshes](renovate.md#refresh-nix-dependency-hashes) for `gitIgnoredAuthors` setup.

## Language jobs

Use a language job for checks that the Nix job does not already cover, and list it in `CI Result`'s `needs`. The language workflows inherit caller permissions, needing `contents: read` on private repositories and adding `id-token: write` on public repositories for `niks3` and Codecov OIDC. Use the same call pattern for Rust, or for a root Node package.

Give native cold builds the full default GitHub job timeout and pass `--print-build-logs` the first time a job enters a dev shell. For Rust, build the shell before restoring the Cargo cache so progress stays visible during toolchain discovery.

### Python

[`python.yml`](../.github/workflows/python.yml) runs `uv run --locked pytest`. For a Python project in a subdirectory, pass `directory` and, when the Python toolchain lives in a separate dev shell, pass its bare flake attribute name in `dev-shell`, matching [`node.yml`](../.github/workflows/node.yml).

```yaml
python:
  permissions:
    contents: read
    id-token: write
  uses: hakulab/devkit/.github/workflows/python.yml@v12
```

Configure the [uv interpreter](hooks.md#declare-uv) and pytest in `pyproject.toml`. On public repositories with `coverage` enabled, the workflow uploads `coverage.xml` from the project directory to Codecov. To upload coverage, add `pytest-cov` to the `dev` group and name the measured package in `source`, because a bare `--cov` can miss modules that no test imports and include unrelated packages on `PYTHONPATH`.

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

[`node.yml`](../.github/workflows/node.yml) installs dependencies with `pnpm install --frozen-lockfile` and runs the `test` script in `package.json`. For a Node package in a subdirectory, pass `directory` and, when the Node toolchain lives in a separate dev shell, pass its bare flake attribute name in `dev-shell`, matching [`workers-deploy.yml`](../.github/workflows/workers-deploy.yml).

```yaml
node:
  permissions:
    contents: read
    id-token: write
  uses: hakulab/devkit/.github/workflows/node.yml@v12
  with:
    directory: web
    dev-shell: web
```

On public repositories with `coverage` enabled, the workflow uploads `coverage/lcov.info` from the package directory to Codecov. To upload Vitest coverage, add `@vitest/coverage-v8` to `devDependencies` and enable the `lcov` reporter in `vitest.config.ts`.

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

Add `cargo-llvm-cov` to the default dev shell, and add `cargo-deny` when the repository has a `deny.toml`. For the `msrv` shell, derive the rust-overlay toolchain from the workspace's `rust-version` so you only need to maintain the MSRV in one place.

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

On Linux, `rust.yml` runs workspace `cargo doc` by default and `cargo deny check` when `deny.toml` is present. Pass `all_features: true` to forward `--all-features` to the Cargo checks, and `msrv: true` to run the MSRV check in `devShells.msrv`. On GitHub-hosted runners, `rust.yml` caches Cargo dependencies with `Swatinem/rust-cache`, while self-hosted runners skip it and rely on their local Cargo cache.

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
  uses: hakulab/devkit/.github/workflows/workers-deploy.yml@v12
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
  uses: hakulab/devkit/.github/actions/workers@v12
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
  uses: hakulab/devkit/.github/workflows/workers-preview.yml@v12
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
    uses: hakulab/devkit/.github/workflows/workers-cleanup.yml@v12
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
