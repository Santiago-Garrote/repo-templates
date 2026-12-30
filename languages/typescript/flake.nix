{
  description = "TypeScript project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    common = {
      url = "github:Santiago-Garrote/repo-templates?dir=module";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ inputs.common.flakeModules.default ];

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

          treefmt = {
            # Biome also formats JSON: leave generated files alone.
            settings.global.excludes = [
              "package-lock.json"
            ];
            programs.biome = {
              enable = true;
              settings.formatter.indentStyle = "space";
            };
          };

          devShells.default = pkgs.mkShell {
            inputsFrom = [ config.devShells.base ];
            packages = with pkgs; [
              nodejs
              biome
            ];
          };
        };
    };
}
