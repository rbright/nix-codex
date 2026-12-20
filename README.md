# nix-codex

[![CI](https://github.com/rbright/nix-codex/actions/workflows/ci.yml/badge.svg)](https://github.com/rbright/nix-codex/actions/workflows/ci.yml)

Nix package for Codex CLI.

Source: [`openai/codex`](https://github.com/openai/codex).

## What this repo provides

- Nix package: `codex` (binaries: `codex` and its Code Mode host `codex-code-mode-host`)
- Nix app output: `.#codex`
- Scripted updater for the version, hash, and `Cargo.lock` pins
- Scheduled GitHub Actions updater that opens update PRs and merges them after CI passes
- Automated GitHub release creation on `codex` version bumps
- Local quality gate (`just`) and GitHub Actions CI

## Quickstart

```sh
# list commands
just --list

# full local validation gate
just check

# run the packaged binary
just run --help
```

## Build and run

```sh
nix build -L 'path:.#codex'
nix run 'path:.#codex' -- --help
```

Success criteria:

- `nix build` exits `0`
- `nix run` prints `codex` CLI usage output

## Update workflow

```sh
# latest stable rust-vX.Y.Z tag from openai/codex
just update

# explicit version forms are accepted
just update 0.104.0
just update v0.104.0
just update rust-v0.104.0
```

`./scripts/update-package.sh` updates:

- `version`
- `src.hash`
- `Cargo.lock` (from upstream `codex-rs`)
- `rustyV8Version` and its per-system V8 sandbox archive and binding hashes from the `openai/codex` `rusty-v8-v<version>` release (the version comes from the `v8` crate in `Cargo.lock`)

Only full release versions are accepted (`X.Y.Z`). Pre-release tags (for example
`rust-v0.105.0-alpha.1`) are ignored/rejected.

### Updater prerequisites

- `awk`
- `git`
- `jq`
- `nix`
- `perl`

Check script usage:

```sh
./scripts/update-package.sh --help
```

## Automated GitHub updates

Workflow: `.github/workflows/update-codex.yml`

- Runs every 6 hours and on manual dispatch.
- Detects the latest stable upstream `rust-vX.Y.Z` tag from `openai/codex`.
- Ignores pre-release tags (alpha/beta/rc) and rejects non-`X.Y.Z` manual overrides.
- If newer than `package.nix`, runs `scripts/update-package.sh`, then runs `just validate-update` before opening/updating a PR.
- `just validate-update` performs lightweight linting plus `nix build --dry-run 'path:.#codex'`.
- Leaves the full `just build` compile to the CI workflow.
- Uses only the workflow `GITHUB_TOKEN`. A PR opened with that token starts no `pull_request` run, so the updater dispatches the `CI` workflow on the PR branch.
- Waits for that `CI` run on the PR head commit, then squash-merges that commit. A failed CI run fails the updater and leaves the PR open.
- After the merge, dispatches the release workflow on `main`, because the `GITHUB_TOKEN` merge starts no push run.

### One-time repository setup

1. In repository settings → **Actions → General**, enable **Allow GitHub Actions to create and approve pull requests**.
2. No secret is required. The workflow grants its `GITHUB_TOKEN` the `actions`, `contents`, and `pull-requests` write permissions it needs.
3. No branch protection is required. The updater waits for CI itself.

Manual trigger:

- Actions → **Update codex package** → **Run workflow**
- Optional input: `version` (accepts `X.Y.Z`, `vX.Y.Z`, or `rust-vX.Y.Z`)

## Automated GitHub releases

Workflow: `.github/workflows/release-codex.yml`

- Runs on pushes to `main` when `package.nix` changes, and on manual dispatch. The updater dispatches it after each merge.
- On a dispatched run, no previous version is known, so it creates the `v<version>` release only when that release does not exist.
- Compares previous and current `package.nix` `version` values.
- Creates a GitHub release + tag named `v<version>` only when the packaged version changes.
- Skips docs-only merges and other changes that do not modify `package.nix` version.

No extra secret is required; it uses the workflow `GITHUB_TOKEN` with `contents: write`.

## Linting and checks

```sh
just fmt
just fmt-check
just lint
just check
```

`just lint` runs:

- `statix`
- `deadnix`
- `nixfmt --check`
- `shellcheck`

`just gitleaks` scans the tree and the full Git history for secrets. CI and `just check` run it, and a pre-commit hook scans staged changes.

## Use from another flake

```nix
{
  inputs.nixCodex.url = "github:rbright/nix-codex";

  outputs = { self, nixpkgs, nixCodex, ... }: {
    nixosConfigurations.my-host = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ({ pkgs, ... }: {
          environment.systemPackages = [
            nixCodex.packages.${pkgs.stdenv.hostPlatform.system}.codex
          ];
        })
      ];
    };
  };
}
```
