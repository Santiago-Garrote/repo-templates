# Applied with this flake's own inputs, so consumers only declare `common`.
{ inputs }:
{ ... }:
{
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
    {
      config,
      pkgs,
      system,
      ...
    }:
    {
      # One formatter for every file type: `nix fmt` / `just fmt`
      treefmt = {
        projectRootFile = "flake.nix";
        # Shared scaffolding is managed by the template: no language formatter should rewrite it.
        settings.global.excludes = [
          ".github/rulesets/*"
          "renovate.json"
          "release-please-config.json"
          ".release-please-manifest.json"
        ];
        programs = {
          nixfmt.enable = true;
          yamlfmt.enable = true;
        };
      };

      # Pre-commit hooks, also run by `nix flake check`
      pre-commit.settings.hooks.treefmt.enable = true;

      # Languages extend this via `inputsFrom = [ config.devShells.base ]`.
      devShells.base = pkgs.mkShell {
        packages = [
          pkgs.just
          pkgs.age
          pkgs.gh
          inputs.agenix.packages.${system}.default
          config.treefmt.build.wrapper
        ];
        shellHook = config.pre-commit.installationScript;
      };
    };
}
