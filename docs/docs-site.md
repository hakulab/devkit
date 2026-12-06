# Docs site

devkit provides a flake dev shell, reusable GitHub Actions workflows, and Renovate rules for documentation sites deployed to Cloudflare Workers.

## Set up the dev shell

Use `dk.mkDocsShell` from [`nix/lib.nix`](../nix/lib.nix) to get Node 26 and pnpm 12 (`dk.nodeToolchain`), `lychee`, and `playwright-driver.browsers` with `PLAYWRIGHT_BROWSERS_PATH` set to `${pkgs.playwright-driver.browsers}`. Pass `name` (default `"docs-website"`) or `extraPackages` (default `[ ]`) to rename the shell or add packages.

In a repository that keeps a docs site alongside other code, expose a dedicated shell and pass its attribute name as `shell` to the workflows.

```nix
devShells.docs = dk.mkDocsShell { };
```

In a standalone docs repository, expose `dk.mkDocsShell { }` as `devShells.default` directly or compose it with [`preCommit`](hooks.md#set-up-the-dev-shell) via `inputsFrom` so callers can omit the `shell` input.

```nix
devShells.default = pkgs.mkShell {
  inputsFrom = [
    preCommit
    (dk.mkDocsShell { })
  ];
};
```

## Check and deploy a docs site

The [`docs.yml`](../.github/workflows/docs.yml) reusable workflow checks a docs package and optionally deploys pull request previews and default-branch builds to Cloudflare Workers.

Define these scripts in the docs site's `package.json`.

- `format:check`, `check`, `lint`, and `build` (writing static files to `dist`)
- `test:e2e` when `e2e: true`
- `deploy` when `deploy: true` (invoked by the [`workers` action](../.github/actions/workers/action.yml))

Call `docs.yml` from a workflow in the consumer repository. Omit workflow-level `cancel-in-progress: true` when `deploy: true` so a running preview or production deployment can finish cleanly.

```yaml
# .github/workflows/docs.yml
name: Docs

on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:

permissions:
  contents: read
  pull-requests: write

jobs:
  docs:
    uses: hakulab/devkit/.github/workflows/docs.yml@v3
    with:
      directory: docs
      shell: docs
      e2e: true
      deploy: true
    secrets:
      CACHIX_AUTH_TOKEN: ${{ secrets.CACHIX_AUTH_TOKEN }}
      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

Grant `contents: read` and `pull-requests: write` on the calling workflow or job even when `deploy: false`, because GitHub validates reusable workflow job permissions statically.

### Workflow jobs

- **Build & Check** (`build`) runs `pnpm install --frozen-lockfile`, `format:check`, `check`, `lint`, and `build`. When `lychee` is enabled, it runs `lychee --offline --root-dir "$PWD/dist" dist` in `directory`, respecting any `lychee.toml` there. When `e2e` is enabled, it runs `pnpm run test:e2e`. When `deploy` is enabled, it uploads `<directory>/dist` as the `docs-dist` artifact.
- **Deploy Preview** (`deploy-preview`) runs after `build` when `deploy: true` on same-repo, non-Dependabot `pull_request` events, queued per PR in `preview-<number>` (`queue: max`). It downloads `docs-dist`, runs the [`workers` action](../.github/actions/workers/action.yml) with `directory` and `dev-shell`, and creates or updates a sticky pull request comment (`<!-- docs-preview -->`) when `applied == 'true'`.
- **Deploy Production** (`deploy-production`) runs after `build` when `deploy: true` on default-branch `push` or `workflow_dispatch` events, queued in `docs-<wrangler-environment || production>` (`queue: max`). It downloads `docs-dist` and deploys through the `workers` action.

### Inputs and secrets

| Input                  | Type    | Default     | Purpose                                                                   |
| ---------------------- | ------- | ----------- | ------------------------------------------------------------------------- |
| `directory`            | string  | `'.'`       | Directory containing the docs site package                                |
| `shell`                | string  | `'default'` | Flake dev shell attribute providing the docs toolchain                    |
| `lychee`               | boolean | `true`      | Check internal links in the built `dist` output with lychee               |
| `e2e`                  | boolean | `false`     | Run Playwright end-to-end tests (`pnpm run test:e2e`)                     |
| `deploy`               | boolean | `false`     | Upload `dist` and deploy PR previews and default-branch builds to Workers |
| `wrangler-environment` | string  | `''`        | Wrangler environment for production deployments                           |
| `sparse-checkout`      | string  | `''`        | Non-cone sparse-checkout patterns passed to `actions/checkout`            |
| `submodules`           | boolean | `false`     | Check out submodules                                                      |

| Secret                  | Required            | Purpose                                                                |
| ----------------------- | ------------------- | ---------------------------------------------------------------------- |
| `CACHIX_AUTH_TOKEN`     | Optional            | Upload token for the `hakula` Cachix cache                             |
| `CLOUDFLARE_API_TOKEN`  | When `deploy: true` | Cloudflare API token for preview and production deployments            |
| `CLOUDFLARE_ACCOUNT_ID` | Optional            | Cloudflare account that owns the Worker if Wrangler omits `account_id` |

See [Check out source](ci.md#check-out-source) and [Cache builds](ci.md#cache-builds) for how `sparse-checkout`, `submodules`, and `CACHIX_AUTH_TOKEN` behave across reusable workflows.

## Clean up pull request previews

When `deploy: true`, add a separate workflow on `pull_request_target: closed` that calls [`docs-cleanup.yml`](../.github/workflows/docs-cleanup.yml) to delete the `pr-<number>` Workers preview for same-repo, non-Dependabot pull requests.

```yaml
# .github/workflows/docs-cleanup.yml
name: Docs Preview Cleanup

on:
  pull_request_target:
    types: [closed]

permissions:
  contents: read
  pull-requests: read

jobs:
  cleanup:
    uses: hakulab/devkit/.github/workflows/docs-cleanup.yml@v3
    with:
      directory: docs
      shell: docs
    secrets:
      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
```

`docs-cleanup.yml` accepts the same `directory`, `shell`, `sparse-checkout`, and `submodules` inputs as `docs.yml`, requires `CLOUDFLARE_API_TOKEN`, and accepts an optional `CLOUDFLARE_ACCOUNT_ID`. Grant `contents: read` and `pull-requests: read` and omit workflow-level `cancel-in-progress: true` so a running cleanup can finish. The workflow uses the same `preview-<number>` (`queue: max`) concurrency group as `deploy-preview` so preview deployments and cleanups serialize, and runs only against the trusted base checkout and lockfile.

## Renovate updates for Astro and Starlight

Extending the [shared Renovate preset](renovate.md#use-the-preset) (`github>hakulab/devkit#v3`, defined in [`default.json`](../default.json)) groups Astro (`astro`, `@astrojs/*`) and Starlight (`starlight-*`) updates by update type.

| Update type | Group name                    | Automerge |
| ----------- | ----------------------------- | --------- |
| Patch       | `Node dependencies`           | Enabled   |
| Minor       | `Astro and Starlight`         | Disabled  |
| Major       | `Astro and Starlight (major)` | Disabled  |
