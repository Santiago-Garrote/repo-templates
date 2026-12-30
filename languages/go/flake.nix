{
  description = "Go project";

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
          modulePath = builtins.head (builtins.match ".*module ([^ \n]+).*" (builtins.readFile ./go.mod));
        in
        {
          # vendorHash must be set to the real hash once the project has dependencies.
          packages.default = pkgs.buildGoModule {
            pname = baseNameOf modulePath;
            version = "0.1.0";
            src = ./.;
            vendorHash = null;
          };

          treefmt.programs.gofmt.enable = true;

          pre-commit.settings.hooks.govet.enable = true;

          devShells.default = pkgs.mkShell {
            inputsFrom = [
              config.devShells.base
              config.packages.default
            ];
            packages = with pkgs; [
              go
              gopls
            ];
          };
        };
    };
}
