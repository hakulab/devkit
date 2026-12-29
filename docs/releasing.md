# Releasing

Consumers use devkit's moving major tag for actions, workflows, and the flake. When the tag moves, actions and workflows pick up the change on their next run, while flake consumers receive it with their next lock update. See [Releasing devkit](../RELEASING.md) for devkit's versioning and rollback policy.

## Release your repository

Follow the [release skill](https://github.com/hakulab/plugins/blob/main/plugins/hakula-workflow/skills/release/SKILL.md) to prepare and publish a release. If your repository publishes its default Nix package with notes from its changelog, use the shared [release workflow](../.github/workflows/release.yml) and meet these requirements before the first tag.

- Make sure `packages.default` builds on both [cache platforms](../.github/workflows/nix-cache.yml), `x86_64-linux` and `aarch64-darwin`. If you need other targets or release assets, [compose a workflow](#write-your-own-release-workflow).
- Use `packages.default.version` with a `v` prefix for the tag and without the prefix in the `CHANGELOG.md` heading, as in `## [1.2.3] - 2026-01-31`. If `.claude-plugin/plugin.json` declares a version, it must also match the package version. A tag containing `-` publishes as a prerelease.
- Run `.github/workflows/ci.yml` on default-branch pushes so it checks the exact commit you will tag.
- On public repositories without `private-repos`, grant `id-token: write` on the calling job so `nix-cache.yml` can push and pin release packages in `niks3` using GitHub OIDC. Non-public repositories and jobs passing `private-repos` omit `id-token: write` and build `.#default.out` without pinning. When the flake uses private inputs, pass `private-repos` with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` as described in [Shared permissions and inputs](ci.md#shared-permissions-and-inputs).

Configure `.github/workflows/tag.yml` to run on pushes of version tags and group concurrent runs by workflow and ref, as in [devkit's tag workflow](../.github/workflows/tag.yml). Grant the permissions shown below to the calling job (omitting `id-token: write` on non-public repositories or jobs passing `private-repos`), since `release.yml` inherits caller permissions for `nix-cache.yml` and GitHub only lets a called workflow reduce the permissions it inherits.

```yaml
jobs:
  release:
    permissions:
      actions: read
      contents: write
      id-token: write
    uses: hakulab/devkit/.github/workflows/release.yml@v12
```

### Draft a changelog

With `gh` authenticated, run the [changelog command](../scripts/changelog.nu) from the root of the repository you are releasing. The shared template starts stable drafts after the previous stable tag and prerelease drafts after the previous version tag. You can supply your own template in the repository's `cliff.toml` and pass `--highlights <file>` whenever the template supports Markdown highlights.

```bash
nix run github:hakulab/devkit/v12#changelog -- v1.2.3
```

### Recover a release

Because pull request CI can test a merge commit, the [CI gate for tags](../.github/actions/tagged-ci/tagged-ci.nu) requires a successful push or dispatch run on the tagged commit. Rerun failed CI jobs or, if your workflow supports it, dispatch a run on the tag.

```bash
gh workflow run ci.yml --ref v1.2.3
```

Once CI passes, rerun the failed release jobs.

To restore a release pin, rebuild the tagged package on the affected system, push its output to `https://niks3.hakula.xyz`, and create the `<repository>-<tag>-<system>` pin with `niks3 pins create`. See [`nix-cache.yml`](../.github/workflows/nix-cache.yml).

### Write your own release workflow

Start from the jobs in [`release.yml`](../.github/workflows/release.yml).

1. Check the version before waiting for CI so a mismatch fails immediately. Grant `actions: read` for the [`tagged-ci` action](../.github/actions/tagged-ci/action.yml) and add `contents: read` if the version check checks out the repository.
2. After CI passes, call [`nix-cache.yml`](../.github/workflows/nix-cache.yml) with `contents: read`, plus `id-token: write` on public repositories without `private-repos`, if the package builds on both cache platforms. Pass `private-repos` with `CI_APP_ID` and `CI_APP_PRIVATE_KEY` when the flake uses private inputs.
3. Make publication depend on every required build and cache pin. In the publish job, check out the tagged commit with `persist-credentials: false`, then download the build artifacts and call [`publish-release`](../.github/actions/publish-release/action.yml) with `contents: write`. List each expected asset path on its own line relative to the repository root, since a glob can match an incomplete set of archives.

### Notify a Homebrew tap

Once every publication job succeeds, call [`homebrew.yml`](../.github/workflows/homebrew.yml) on tag runs only. The workflow forwards the full tag to the tap, including any prerelease suffix.

- Pass the formula name as `formula`, and set `tap-repository` if the tap repository is not `homebrew-tap`. The tap must have the same owner as the caller and an `update.yml` workflow on `main` that accepts `formula` and `tag`.
- Install the GitHub App on the tap with Actions write access and pass its client ID as `RELEASE_APP_ID` and its private key as `RELEASE_APP_PRIVATE_KEY`.
