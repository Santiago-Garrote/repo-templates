# repo-templates

Nix-ready project scaffolding. Every language gets the same CI/CD, hooks, branch rules and task API; a language only
changes what the `just` commands run.

## Prerequisites

- **Nix** with flakes enabled (`experimental-features = nix-command flakes`). Linux is what this is tested on; macOS is
  declared in the flakes but untested. On Windows use WSL.
- **git** and a GitHub account. Everything else (`just`, `gh`, `age`, `agenix`, the language toolchain) comes from the
  project's dev shell.
- **direnv** with nix-direnv is recommended: `.envrc` runs `use flake` and decrypts secrets on `direnv allow`. Without it
  use `nix develop -c just <recipe>`.
- **`gh auth login`** before `just gh-setup`, with admin rights on the repo.
- Branch rulesets need a **public repo or GitHub Pro**; `just gh-setup` tells you if they are unavailable.

## Use it

```bash
mkdir my-app && cd my-app && git init -b main
nix run github:Santiago-Garrote/repo-templates -- rust    # or: typescript
git add -A && git commit -m "chore: initial commit"
gh repo create my-app --public --source . --push           # push BEFORE gh-setup
nix develop -c just gh-setup                               # branch ruleset + release app credentials
```

**Forking:** run the scaffolder from your fork (`nix run github:<you>/repo-templates -- rust`) and the generated
project depends on your fork's `module/`, not on the original. Elsewhere, change the owner in the root `flake.nix`.

Run it with no arguments to list languages. An optional second argument sets the target directory and an optional third
the project name; by default the name is the directory name (lowercased, other characters become `-`), and it replaces the
placeholder `app` in `Cargo.toml`, `package.json`, the lockfiles and `release-please-config.json`. It refuses to write
into a directory that already has files (a lone `.git` is fine).

Then replace the placeholder step in `.github/workflows/_deploy.yml` with your real deploy.

## What you get

| Command | Does |
|---|---|
| `just fmt` / `just fmt-check` | format / check formatting (treefmt) |
| `just lint` | the language's linter and type checks |
| `just test` | test suite |
| `just build` | `nix build` |
| `just run` | run the app |
| `just gh-setup` | one-time repo setup (see below) |

CI runs these same recipes through `nix develop`, so what passes locally passes in CI.

### Workflows

Every workflow does one thing. *Real* workflows (`_*.yml`) and the `setup-nix` action hold the logic; *facades* only
choose triggers and order.

| Facade | Trigger | Composes |
|---|---|---|
| `ci.yml` | PR, push to `main` | `_fmt`, `_lint`, `_test`, `_build`, then `ci-ok` |
| `release.yml` | push to `main` | `_release` (release-please opens/updates the release PR) |
| `cd.yml` | `v*` tag | `_build`, `_deploy` (placeholder) |

### Branch rules

`.github/rulesets/main.json`, applied by `just gh-setup`: no deletion or force pushes, linear history, PRs required
(squash only, 0 approvals), branch must be up to date, and the single check `ci-ok` must pass. `ci-ok` depends on all CI
jobs; add new jobs to its `needs`. Rulesets on private repos need GitHub Pro.

PR titles must be conventional commits (`feat: ...`, `fix: ...`): squash merging turns them into the commits
release-please reads.

### Releases

release-please opens a release PR from conventional commits. Merging it tags `vX.Y.Z`, which triggers `cd.yml`. It uses
a GitHub App token so the release PR and the tag trigger workflows (the default `GITHUB_TOKEN` does not).

The app is optional. Without one, `just gh-setup` falls back to `GITHUB_TOKEN`: releases still work, but the release PR
does not run CI and the tag does not trigger `cd.yml`, so deploy it by hand or create the app later and re-run
`just gh-setup`. In that mode the ruleset lets repository admins merge the release PR past `ci-ok`.

### Secrets

Everything a repo needs that is not in git (an `.env`, a credential file) is committed **encrypted** under `secrets/`,
so deleting the repo, cloning it and running `direnv allow` brings it all back. It is encrypted with [agenix](https://github.com/ryantm/agenix) to your age key. `.envrc` sources
`secrets/use-secrets.sh`, which decrypts everything on `direnv allow`.

One-time per machine: `mkdir -p ~/.config/age && age-keygen -o ~/.config/age/key.txt` (or point `AGE_KEY_FILE` at an
existing key), and keep a backup of that file: without it the secrets cannot be recovered.

- `secrets/env.age`: dotenv text (`KEY="value"`), exported into the environment, never written to disk.
  `just secrets-edit` creates or edits it.
  Without a terminal it reads the secret from stdin: `printf "KEY=v\n" | just secrets-edit`.
- `secrets/files/<path>.age`: restored to `<path>` (mode 600) when `<path>` is gitignored. `just secrets-add-file <path>`.
- `just secrets-rekey` re-encrypts everything after the master key changes.
- `secrets/recipients.txt` holds the **public** key and is committed; `secrets/agenix-rules.nix` reads it. The files are
  plain age files, so `age -d -i ~/.config/age/key.txt <file>` decrypts them.

A repo may be public: the ciphertext stays in git history forever, so protect the key and rotate secrets that leak.
Without the key, `direnv allow` prints a warning and the shell loads without the secrets.

### Dependencies

`renovate.json` covers actions, flake inputs and lockfiles. Install the Renovate GitHub App once on your account with
"All repositories".

## One-time setup (per machine/account)

Optional, but recommended for releases (see "Releases"):

1. Create a GitHub App (Settings → Developer settings → GitHub Apps): no webhook, repository permissions
   **Contents: read & write** and **Pull requests: read & write**, installable on your account only. Generate a private
   key and install the app on all repositories.
2. Store the key outside any repo, e.g. `~/.secrets/release-app.pem` (`chmod 600`).
3. Create `~/.config/repo-templates/env`:

   ```
   RELEASE_APP_ID=<app id>
   RELEASE_APP_KEY_FILE=/home/you/.secrets/release-app.pem
   ```

`just gh-setup` reads that file (or the same variables from the environment), stores them as the
`RELEASE_APP_ID` variable and `RELEASE_APP_PRIVATE_KEY` secret, and creates or updates the ruleset. It is safe to
re-run. The `release` workflow stays skipped until `gh-setup` has run, so a fresh repo does not start red.

## Layout

```
common/                 shared by every language, written once
  .github/              workflows, setup-nix action, ruleset
  renovate.json, .envrc, .release-please-manifest.json
  common.just           default, fmt, fmt-check, build, gh-setup
  secrets/agenix-rules.nix  encrypts every secrets/**/*.age to secrets/recipients.txt
module/                 the shared flake (`?dir=module`): treefmt, git-hooks, agenix, base dev shell
languages/<lang>/       only what differs
  justfile              `import 'common.just'` + lint, test, run
  flake.nix             inputs: nixpkgs, flake-parts, common; adds package, toolchain, formatters/hooks
  release-please-config.json, sources, lockfiles
```

The scaffolder (`flake.nix`) copies `common/`, then the language on top, and merges `.gitignore` entries. The Nix
logic is not copied: a scaffolded `flake.nix` depends on `module/` as its `common` input, so improvements reach existing
repos with `nix flake update common` (Renovate opens that PR). To test a local change, lock with
`nix flake lock --override-input common path:/path/to/repo-templates/module`. Derivation-backed
`templates` are rejected by pure evaluation, so `nix flake init -t` is not used.

## Add a language

1. Create `languages/<lang>/` with a `flake.nix` that imports `inputs.common.flakeModules.default`, defines
   `packages.default`, adds its treefmt programs and hooks, and extends `devShells.base`.
2. Add a `justfile` that starts with `import 'common.just'` and defines `lint`, `test` and `run`.
3. Add `release-please-config.json` (set `release-type`, keep `"include-component-in-tag": false`) and a `.gitignore`.
4. Make sure a fresh scaffold is a fixed point: `just fmt` should change nothing.
5. Add a job for it in the root `.github/workflows/ci.yml`.

Shared files (`common/`) are excluded from language formatters; keep them language-neutral.

## Testing this repo

The root `ci.yml` scaffolds each language into a temp directory and runs `nix flake check`, lint, test and build.
