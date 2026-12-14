{
  description = "TypeScript project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.git-hooks.flakeModule
      ];

      perSystem =
        { config, pkgs, ... }:
        let
          packageJson = builtins.fromJSON (builtins.readFile ./package.json);
        in
        {
          # Deps come straight from package-lock.json: no npmDepsHash to maintain.
          packages.default = pkgs.buildNpmPackage {
            pname = packageJson.name;
            version = packageJson.version;
            src = ./.;
            npmDeps = pkgs.importNpmLock { npmRoot = ./.; };
            npmConfigHook = pkgs.importNpmLock.npmConfigHook;
            nativeBuildInputs = [ pkgs.makeWrapper ];
            installPhase = ''
              runHook preInstall
              mkdir -p $out/lib/${packageJson.name} $out/bin
              cp -r dist package.json $out/lib/${packageJson.name}/
              makeWrapper ${pkgs.nodejs}/bin/node $out/bin/${packageJson.name} \
                --add-flags $out/lib/${packageJson.name}/dist/main.js
              runHook postInstall
            '';
          };

          # One formatter for every file type: `nix fmt` / `just fmt`
          treefmt = {
            projectRootFile = "flake.nix";
            settings.global.excludes = [
              "package-lock.json"
              ".github/rulesets/*"
            ];
            programs = {
              biome.enable = true;
              nixfmt.enable = true;
              yamlfmt.enable = true;
            };
          };

          # Pre-commit hooks, also run by `nix flake check`
          pre-commit.settings.hooks = {
            treefmt.enable = true;
          };

          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              nodejs
              biome
              just
              config.treefmt.build.wrapper
            ];
            shellHook = config.pre-commit.installationScript;
          };
        };
    };
}
