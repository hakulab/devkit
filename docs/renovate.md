# Renovate preset

## Use the preset

Extend the [shared preset][default-json] in the consumer's `.github/renovate.json`.

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>hakulab/devkit#v12"]
}
```

| Preset reference                | When consumers pick up changes                |
| ------------------------------- | --------------------------------------------- |
| `github>hakulab/devkit#v12`     | On a stable release within the selected major |
| `github>hakulab/devkit#v12.0.0` | When the consumer changes the pin             |
| `github>hakulab/devkit`         | On the next run after a default-branch change |

## Package grouping and automerge

The preset groups dependency updates in [`default.json`][default-json] and enables `automerge` where CI gates broken updates.

| Scope            | Update types    | Group name                  | Automerge |
| ---------------- | --------------- | --------------------------- | --------- |
| `cargo`          | minor and patch | `Rust dependencies`         | Enabled   |
| `cargo`          | major           | `Rust dependencies (major)` | Enabled   |
| `npm`            | minor and patch | `Node dependencies`         | Enabled   |
| `npm`            | major           | `Node dependencies (major)` | Enabled   |
| `nix`            | all             | `flake inputs`              | Enabled   |
| `github-actions` | all             | `GitHub Actions`            | Disabled  |
| `hakulab/devkit` | all             | `devkit`                    | Disabled  |

## Refresh Nix dependency hashes

When an update changes locked dependencies, refresh the corresponding fixed-output hashes.

### Automated refresh

Pass `secrets: inherit` (with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` configured) and optional `update-packages` on [`nix.yml`][nix-yml] to run `nix flake lock` and refresh any configured package hashes on Renovate's branch. The shared preset already lists `hakula-ci-bot[bot]` (`370267294+hakula-ci-bot[bot]@users.noreply.github.com`) in `gitIgnoredAuthors`, so consumers using `hakula-ci-bot` keep rebasing and automerge working without setting it in `.github/renovate.json`.

When using a different GitHub App, override `gitIgnoredAuthors` in `.github/renovate.json` with the bot's commit author.

```json
{
  "gitIgnoredAuthors": [
    "<id>+<app-slug>[bot]@users.noreply.github.com"
  ]
}
```

Look up the bot user ID for `<id>` with `gh api users/<app-slug>[bot] --jq .id` (the bot account's user ID, distinct from the GitHub App ID).

### Manual refresh

When refreshing hashes manually on a package that uses `fetchPnpmDeps` with `--prod`, disable automerge for its runtime dependencies in the consumer's `.github/renovate.json` so you can refresh the hash before merging, and group runtime updates separately so `devDependencies` still automerge through the shared preset's `Node dependencies` and `Node dependencies (major)` rules.

```json
{
  "lockFileMaintenance": { "automerge": false },
  "packageRules": [
    {
      "matchManagers": ["npm"],
      "matchDepTypes": ["dependencies", "pnpm-workspace.overrides"],
      "matchUpdateTypes": ["minor", "patch"],
      "groupName": "Node runtime dependencies"
    },
    {
      "matchManagers": ["npm"],
      "matchDepTypes": ["dependencies", "pnpm-workspace.overrides"],
      "matchUpdateTypes": ["major"],
      "groupName": "Node runtime dependencies (major)"
    },
    {
      "matchManagers": ["npm"],
      "matchDepTypes": ["dependencies", "pnpm-workspace.overrides"],
      "automerge": false
    }
  ]
}
```

A fetcher that hashes the full lockfile covers every dependency, so disable automerge for all npm updates.

Run `nix-update` from the flake root on the Renovate branch, replacing `default` with the package's attribute name if needed.

```bash
nix run nixpkgs#nix-update -- --flake --version=skip default
```

Review the diff and commit the refreshed hash. Merge the pull request promptly because Renovate stops updating the branch once it sees your commit.

## Update devkit major references

The preset updates devkit references in `flake.nix` and Markdown files other than `CHANGELOG.md`. It inherits `config:recommended`'s ignored paths and also skips `**/fixtures/**`.

To exclude more paths from these updates, add them to top-level `ignorePaths` for all managers or `regex.ignorePaths` for regex managers only. Both settings replace the inherited array, so retain applicable paths from the preset and your top-level configuration alongside the additions.

When the repository runs [`nix.yml`][nix-yml] with `secrets: inherit` (and `CI_APP_ID` / `CI_APP_PRIVATE_KEY` configured), it refreshes `flake.lock` automatically on devkit major update PRs. In repositories that do not run `nix.yml`, run `nix flake update devkit` on the PR branch before merging so the flake lock follows the new major reference.

[default-json]: ../default.json
[nix-yml]: ci.md#refresh-nix-hashes
