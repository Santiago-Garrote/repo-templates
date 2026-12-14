{
  description = "Nix-ready project templates: one task API, CI/CD wired, hooks included";

  outputs = _: {
    templates.rust = {
      path = ./templates/rust;
      description = "Rust: crane-free nixpkgs build, treefmt, git-hooks, just API, GitHub Actions CI/CD";
    };
    templates.default = {
      path = ./templates/rust;
      description = "Default template (rust)";
    };
  };
}
