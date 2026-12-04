{
  description = "Development environment for nix-vite-plus";

  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    # repo-hooks finds the events to register by running hk with this nixpkgs' git, which needs
    # config-based hooks (Git 2.54+), and its hk is on ryoppippi.cachix.org only as built with
    # its own pinned nixpkgs. So this flake follows repo-hooks' nixpkgs, not the other way round.
    nixpkgs.follows = "repo-hooks/nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";

    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.repo-hooks.flakeModules.default
      ];

      systems = import ../nix/systems.nix;

      perSystem =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          treefmt = lib.getExe config.treefmt.build.wrapper;
        in
        {
          treefmt = {
            # treefmt's own detection asks git for the top level. The default,
            # `.git/config`, only exists in the main checkout: from a linked
            # worktree, where `.git` is a file, it resolved to the main checkout
            # and formatted that tree instead of the one treefmt ran in.
            projectRootFile = null;
            programs = {
              nixfmt.enable = true;
              deadnix.enable = true;
              statix.enable = true;
              typos.enable = true;
              oxfmt.enable = true;
            };
            settings.formatter.renovate-config-validator = {
              command = "${pkgs.renovate}/bin/renovate-config-validator";
              options = [ "--strict" ];
              includes = [ "renovate.json" ];
            };
          };

          repo-hooks = {
            src = ./..;
            settings.hooks.pre-commit = {
              fix = true;
              stash = "git";
              steps = {
                treefmt = {
                  glob = "**/*";
                  check = "${treefmt} --fail-on-change --no-cache {{files}}";
                  fix = "${treefmt} {{files}}";
                };
                gitleaks = {
                  depends = [ "treefmt" ];
                  check = "${lib.getExe pkgs.gitleaks} protect --staged --config .gitleaks.toml";
                };
              };
            };
          };

          packages = {
            inherit (pkgs) typos typos-lsp;
          };

          devShells.default = pkgs.mkShellNoCC {
            inherit (config.repo-hooks) shellHook;
            packages = [
              config.repo-hooks.runner
              config.packages.typos
              config.packages.typos-lsp
              pkgs.gitleaks
            ];
          };
        };
    };
}
