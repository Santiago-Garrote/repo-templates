{
  description = "Nix-ready project scaffolding: one task API, CI/CD wired, hooks included";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      languages = builtins.attrNames (builtins.readDir ./languages);
      # A fork scaffolds projects that depend on its own module; a local checkout keeps the default.
      upstream = "github:Santiago-Garrote/repo-templates";
      source =
        if self.sourceInfo ? owner && self.sourceInfo ? repo then
          "github:${self.sourceInfo.owner}/${self.sourceInfo.repo}"
        else
          upstream;
    in
    {
      # nix run github:<you>/repo-templates -- <language> [dir]
      packages = forAllSystems (pkgs: {
        default = pkgs.writeShellApplication {
          name = "repo-templates";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.findutils
            pkgs.rsync
          ];
          text = ''
            usage() { echo "usage: repo-templates <${builtins.concatStringsSep "|" languages}> [dir] [name]" >&2; exit 2; }
            [ $# -ge 1 ] || usage
            lang=$1
            dir=''${2:-.}
            name_arg=''${3:-}
            common=${./common}
            langdir=${./languages}/$lang
            [ -d "$langdir" ] || usage
            mkdir -p "$dir"
            # Refuse to touch a directory that already has content (a lone .git is fine).
            if [ -n "$(find "$dir" -mindepth 1 -maxdepth 1 ! -name .git -print -quit)" ]; then
              echo "$dir is not empty" >&2
              exit 1
            fi
            chmod_flags=("--chmod=Du+rwx,Fu+rw,go+rX")
            # Shared scaffolding first, then the language on top; .gitignore entries are merged.
            rsync -r "''${chmod_flags[@]}" "$common/" "$dir/"
            rsync -r "''${chmod_flags[@]}" --exclude=/.gitignore "$langdir/" "$dir/"
            [ ! -f "$langdir/.gitignore" ] || cat "$langdir/.gitignore" >> "$dir/.gitignore"
            sed -i "s|${upstream}|${source}|" "$dir/flake.nix"
            # Name the project after its directory (or the third argument) instead of the placeholder "app".
            name=''${name_arg:-$(basename "$(realpath "$dir")")}
            name=$(printf "%s" "''${name,,}" | tr -c "a-z0-9_-" "-")
            [[ $name =~ ^[a-z][a-z0-9_-]*$ ]] || name=app
            if [ "$name" != app ]; then
              find "$dir" -type f \( -name Cargo.toml -o -name Cargo.lock -o -name package.json \
                -o -name package-lock.json -o -name release-please-config.json \) -exec sed -i -E \
                -e "s/^name = \"app\"/name = \"$name\"/" \
                -e "s/\"name\": \"app\"/\"name\": \"$name\"/" \
                -e "s/\"package-name\": \"app\"/\"package-name\": \"$name\"/" {} +
            fi
            echo "scaffolded $lang into $dir"
          '';
        };
      });

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = nixpkgs.lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        };
      });
    };
}
