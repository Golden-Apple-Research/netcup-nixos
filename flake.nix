{
  description = "NixOS-26.11-Diagnose-ISO fuer statisches IPv6 auf einem Netcup-VPS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.netcup-diagnostics = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./configuration.nix
          ./network.nix
          ./tools.nix
        ];
      };

      packages.${system} = {
        netcup-iso = self.nixosConfigurations.netcup-diagnostics.config.system.build.isoImage;
        default = self.packages.${system}.netcup-iso;
      };

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}
