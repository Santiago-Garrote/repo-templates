{
  description = "Nix-ready project templates: one task API, CI/CD wired, hooks included";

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
    in
    {
      templates = {
        rust = {
          path = ./templates/rust;
          description = "Rust: nixpkgs build, treefmt, git-hooks, just API, GitHub Actions CI/CD";
        };
        typescript = {
          path = ./templates/typescript;
          description = "TypeScript: lockfile-based Nix build, Biome, just API, GitHub Actions CI/CD";
        };
        default = self.templates.rust;
      };

      # Files that must be identical in every template (CI, rulesets, renovate).
      checks = forAllSystems (pkgs: {
        shared-files-in-sync =
          pkgs.runCommand "shared-files-in-sync"
            {
              nativeBuildInputs = [ pkgs.diffutils ];
            }
            ''
              cd ${./templates}
              for t in */; do
                t=''${t%/}
                [ "$t" = rust ] && continue
                for p in .github renovate.json .envrc; do
                  diff -r "rust/$p" "$t/$p" || { echo "$t/$p drifted from rust/$p"; exit 1; }
                done
              done
              touch $out
            '';
      });
    };
}
