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

# Secrets are committed encrypted to the master age key (see README, "Secrets").
# secrets/env.age is dotenv text exported by `use secrets` in .envrc;
# secrets/files/<path>.age is restored to <path>, which must be gitignored.

# Edit (or create) secrets/<name>.age in $EDITOR; the default is the dotenv file.
secrets-edit name="env":
    #!/usr/bin/env bash
    set -euo pipefail
    key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"
    [ -r "$key" ] || { echo "no age key at $key: run 'just secrets-restore' in ~/.dotfiles" >&2; exit 1; }
    mkdir -p secrets
    [ -f secrets/recipients.txt ] || age-keygen -y "$key" > secrets/recipients.txt
    tmp=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/secrets.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    [ ! -f "secrets/{{name}}.age" ] || age -d -i "$key" -o "$tmp" "secrets/{{name}}.age"
    "${EDITOR:-vi}" "$tmp"
    age -R secrets/recipients.txt -o "secrets/{{name}}.age" "$tmp"
    echo "encrypted secrets/{{name}}.age"

# Encrypt an existing gitignored file (a credential, a .pem) so `direnv allow` restores it.
secrets-add-file path:
    #!/usr/bin/env bash
    set -euo pipefail
    git check-ignore -q -- "{{path}}" || { echo "{{path}} is not gitignored: add it to .gitignore first" >&2; exit 1; }
    [ -f secrets/recipients.txt ] || { echo "run 'just secrets-edit' once to create secrets/recipients.txt" >&2; exit 1; }
    mkdir -p "secrets/files/$(dirname "{{path}}")"
    age -R secrets/recipients.txt -o "secrets/files/{{path}}.age" "{{path}}"
    echo "encrypted secrets/files/{{path}}.age"

# Re-encrypt every secret to the recipients in secrets/recipients.txt (after changing the master key).
secrets-rekey:
    #!/usr/bin/env bash
    set -euo pipefail
    key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"
    tmp=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/secrets.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    find secrets -name '*.age' -print0 | while IFS= read -r -d '' f; do
      age -d -i "$key" -o "$tmp" "$f" && age -R secrets/recipients.txt -o "$f" "$tmp"
      echo "re-encrypted $f"
    done
