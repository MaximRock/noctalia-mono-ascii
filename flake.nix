{
  description = "MaximRock/noctalia-mono-ascii — Noctalia desktop widgets in mono-ascii style";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;

      homeManagerModule = import ./nix/home-module.nix {
        source = self.outPath;
      };
    in
    {
      # Home Manager module. Use together with Noctalia's Home Manager module
      # (inputs.noctalia.homeModules.default):
      #
      #   imports = [
      #     inputs.noctalia.homeModules.default
      #     inputs.noctalia-mono-ascii.homeManagerModules.default
      #   ];
      #   noctalia-mono-ascii.enable = true;
      homeManagerModules = {
        default = homeManagerModule;
        noctalia-mono-ascii = homeManagerModule;
      };

      # Alias matching Noctalia's own flake output name.
      homeModules = {
        default = homeManagerModule;
        noctalia-mono-ascii = homeManagerModule;
      };

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              git
              gh
            ];
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
    };
}
