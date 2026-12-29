{
  description = "Rust project";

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
          cargoToml = builtins.fromTOML (builtins.readFile ./Cargo.toml);
        in
        {
          packages.default = pkgs.rustPlatform.buildRustPackage {
            pname = cargoToml.package.name;
            version = cargoToml.package.version;
            src = ./.;
            cargoLock.lockFile = ./Cargo.lock;
          };

          treefmt.programs = {
            rustfmt.enable = true;
            taplo.enable = true;
          };

          pre-commit.settings.hooks.clippy = {
            enable = true;
            packageOverrides = {
              cargo = pkgs.cargo;
              clippy = pkgs.clippy;
            };
          };

          devShells.default = pkgs.mkShell {
            inputsFrom = [
              config.devShells.base
              config.packages.default
            ];
            packages = with pkgs; [
              cargo
              rustc
              clippy
              rustfmt
              rust-analyzer
            ];
          };
        };
    };
}
