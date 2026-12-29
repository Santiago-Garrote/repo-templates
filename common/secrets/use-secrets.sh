# direnv helper, sourced by .envrc: `use_secrets` decrypts the committed secrets.
#
# Layout (all committed, all encrypted to the age key in secrets/recipients.txt):
#   secrets/env.age              dotenv text, exported into the environment
#   secrets/files/<path>.age     restored to <path> in the repository (mode 600)
#
# Decryption never writes the environment to disk. A missing key or a failed
# decryption only logs: the shell keeps loading.
use_secrets() {
  local dir="${1:-secrets}"
  local key="${AGE_KEY_FILE:-$HOME/.config/age/key.txt}"

  [[ -d $dir ]] || return 0
  watch_dir "$dir"

  if [[ ! -r $key ]]; then
    log_status "secrets: no age key at $key, skipping (create one: age-keygen -o $key)"
    return 0
  fi

  if [[ -f $dir/env.age ]]; then
    local env_text
    if env_text=$(age -d -i "$key" "$dir/env.age"); then
      eval "$(direnv dotenv bash <(printf '%s\n' "$env_text"))"
    else
      log_error "secrets: cannot decrypt $dir/env.age"
    fi
  fi

  local encrypted target tmp
  while IFS= read -r -d '' encrypted; do
    target="${encrypted#"$dir"/files/}"
    target="${target%.age}"
    if ! git check-ignore -q -- "$target"; then
      log_error "secrets: $target is not gitignored, refusing to write it"
      continue
    fi
    tmp=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/secrets.XXXXXX")
    if age -d -i "$key" -o "$tmp" "$encrypted"; then
      if ! cmp -s "$tmp" "$target"; then
        mkdir -p "$(dirname "$target")"
        install -m 600 "$tmp" "$target"
        log_status "secrets: restored $target"
      fi
    else
      log_error "secrets: cannot decrypt $encrypted"
    fi
    rm -f "$tmp"
  done < <(find "$dir/files" -type f -name '*.age' -print0 2>/dev/null)
}
