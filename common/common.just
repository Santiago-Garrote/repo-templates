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
    rules=.github/rulesets/main.json
    if [ -n "${RELEASE_APP_ID:-}" ]; then
      [ -f "${RELEASE_APP_KEY_FILE:-}" ] || { echo "RELEASE_APP_KEY_FILE must point to the app .pem" >&2; exit 1; }
      gh variable set RELEASE_APP_ID --body "$RELEASE_APP_ID"
      gh secret set RELEASE_APP_PRIVATE_KEY < "$RELEASE_APP_KEY_FILE"
    else
      echo "RELEASE_APP_ID is not set: releases will use GITHUB_TOKEN." >&2
      echo "  Release PRs will not run CI and tags will not trigger cd.yml (see README, 'Releases')." >&2
      gh api -X PUT repos/{owner}/{repo}/actions/permissions/workflow \
        -f default_workflow_permissions=write -F can_approve_pull_request_reviews=true >/dev/null
      # Without CI on the release PR, ci-ok never passes: let repository admins merge it past the ruleset.
      rules=$(mktemp)
      trap 'rm -f "$rules"' EXIT
      sed 's|"enforcement": "active",|&\n  "bypass_actors": [{"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "pull_request"}],|' \
        .github/rulesets/main.json > "$rules"
    fi
    apply_ruleset() {
      local id
      id=$(gh api repos/{owner}/{repo}/rulesets --jq '.[] | select(.name=="main") | .id')
      if [ -n "$id" ]; then
        gh api -X PUT "repos/{owner}/{repo}/rulesets/$id" --input "$rules" >/dev/null
      else
        gh api -X POST repos/{owner}/{repo}/rulesets --input "$rules" >/dev/null
      fi
    }
    if ! out=$(apply_ruleset 2>&1); then
      echo "Branch ruleset NOT applied: $out" >&2
      echo "  Rulesets need a public repo or GitHub Pro. The rest of the setup is done." >&2
    fi
    gh variable set REPO_CONFIGURED --body true
    echo "repo configured"

# Secrets are committed encrypted with agenix to the master age key (see README, "Secrets").
# secrets/env.age is dotenv text exported by `use secrets` in .envrc;
# secrets/files/<path>.age is restored to <path>, which must be gitignored.
# secrets/agenix-rules.nix encrypts every secrets/**/*.age to secrets/recipients.txt.

# Edit (or create) secrets/<name>.age in $EDITOR; the default is the dotenv file.
secrets-edit name="env":
    #!/usr/bin/env bash
    set -euo pipefail
    key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"
    [ -r "$key" ] || { echo "no age key at $key: create one with 'age-keygen -o $key'" >&2; exit 1; }
    mkdir -p secrets
    [ -f secrets/recipients.txt ] || age-keygen -y "$key" > secrets/recipients.txt
    cd secrets
    AGENIX_RULES="$PWD/agenix-rules.nix" SECRET_NAME="{{name}}.age" agenix -e "{{name}}.age" -i "$key"

# Encrypt an existing gitignored file (a credential, a .pem) so `direnv allow` restores it.
secrets-add-file path:
    #!/usr/bin/env bash
    set -euo pipefail
    key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"
    [ -r "$key" ] || { echo "no age key at $key: create one with 'age-keygen -o $key'" >&2; exit 1; }
    git check-ignore -q -- "{{path}}" || { echo "{{path}} is not gitignored: add it to .gitignore first" >&2; exit 1; }
    mkdir -p "secrets/files/$(dirname "{{path}}")"
    [ -f secrets/recipients.txt ] || age-keygen -y "$key" > secrets/recipients.txt
    cd secrets
    AGENIX_RULES="$PWD/agenix-rules.nix" SECRET_NAME="files/{{path}}.age" agenix -e "files/{{path}}.age" -i "$key" < "../{{path}}"
    echo "encrypted secrets/files/{{path}}.age"

# Re-encrypt every secret to the recipients in secrets/recipients.txt (after changing the master key).
secrets-rekey:
    #!/usr/bin/env bash
    set -euo pipefail
    key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"
    cd secrets
    AGENIX_RULES="$PWD/agenix-rules.nix" agenix -r -i "$key"
