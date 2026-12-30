{
  description = "MacUp development environment and build commands";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    updater = {
      url = "github:osbyrne/app-updater";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      git-hooks,
      updater,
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
            isDarwin = nixpkgs.lib.hasSuffix "-darwin" system;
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
            # Nix is the build interface, but Xcode, codesign, hdiutil and the
            # rustup toolchain are macOS/host tools, so the build runs in
            # the checkout with the host PATH.
            mkCommand =
              name:
              pkgs.writeShellApplication {
                name = "macup-${name}";
                runtimeInputs = [ pkgs.zsh ];
                text = ''
                  exec zsh ${./build.zsh} ${name}
                '';
              };
            mkApp =
              name:
              nixpkgs.lib.optionalAttrs isDarwin {
                ${name} = {
                  type = "app";
                  program = "${mkCommand name}/bin/macup-${name}";
                  meta.description = "macup ${name}";
                };
              };
          in
          f {
            inherit
              pkgs
              preCommit
              mkApp
              system
              ;
          }
        );
    in
    {
      packages = forAllSystems (
        { pkgs, system, ... }:
        pkgs.lib.optionalAttrs (system == "aarch64-darwin") (
          let
            macup = pkgs.callPackage ./packaging/macos/prebuilt.nix { };
            updaterDist = updater.packages.${system}.app-updater-dist;
          in
          {
            inherit macup;
            # Consume the versioned distribution boundary, not app-updater's
            # internal default package or build glue.
            app-updater = updaterDist;
            app-updater-dist = updaterDist;
            default = macup;
            default-bin = macup;
          }
        )
      );

      apps = forAllSystems (
        { mkApp, ... }:
        mkApp "test" // mkApp "app" // mkApp "dmg"
      );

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
