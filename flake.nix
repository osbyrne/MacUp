{
  description = "MacUp development environment";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      git-hooks,
    }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          let
            pkgs = nixpkgs.legacyPackages.${system};
            runHooks =
              if git-hooks.lib ? ${system} then
                git-hooks.lib.${system}.run
              else
                (import "${git-hooks}/nix" {
                  inherit nixpkgs system;
                  isFlakes = true;
                }).run;
            preCommit = runHooks {
              src = ./.;
              hooks = {
                nixfmt.enable = true;
                check-merge-conflicts.enable = true;
                oxfmt.enable = true;
                oxlint.enable = true;
              };
            };
          in
          f {
            inherit pkgs system preCommit;
          }
        );
    in
    {
      checks = forAllSystems (
        { preCommit, ... }:
        {
          pre-commit-check = preCommit;
        }
      );

      devShells = forAllSystems (
        { pkgs, preCommit, ... }:
        {
          default = pkgs.mkShellNoCC {
            packages = [
              pkgs.gnumake
              pkgs.bun
              pkgs.oxlint
              pkgs.oxfmt
            ]
            ++ preCommit.enabledPackages;
            shellHook = preCommit.shellHook;
          };
        }
      );
    };
}
