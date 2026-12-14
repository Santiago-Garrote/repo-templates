# Shared task API. Language justfiles import this and add lint/test/run.
# Same recipe names in every language, locally and in CI.
default:
    @just --list

fmt:
    treefmt

fmt-check:
    treefmt --ci

build:
    nix build

# One command to configure a new repo (needs `gh` auth, safe to re-run):
# applies the branch ruleset and stores the release app credentials.
# Reads RELEASE_APP_ID and RELEASE_APP_KEY_FILE from the env or ~/.config/repo-templates/env.
gh-setup:
    #!/usr/bin/env bash
    set -euo pipefail
    # shellcheck disable=SC1090
    [ -f "${REPO_TEMPLATES_ENV:-$HOME/.config/repo-templates/env}" ] && . "${REPO_TEMPLATES_ENV:-$HOME/.config/repo-templates/env}"
    : "${RELEASE_APP_ID:?set RELEASE_APP_ID}"
    [ -f "${RELEASE_APP_KEY_FILE:-}" ] || { echo "RELEASE_APP_KEY_FILE must point to the app .pem" >&2; exit 1; }
    gh variable set RELEASE_APP_ID --body "$RELEASE_APP_ID"
    gh secret set RELEASE_APP_PRIVATE_KEY < "$RELEASE_APP_KEY_FILE"
    id=$(gh api repos/{owner}/{repo}/rulesets --jq '.[] | select(.name=="main") | .id')
    if [ -n "$id" ]; then
      gh api -X PUT "repos/{owner}/{repo}/rulesets/$id" --input .github/rulesets/main.json >/dev/null
    else
      gh api -X POST repos/{owner}/{repo}/rulesets --input .github/rulesets/main.json >/dev/null
    fi
    echo "repo configured"
