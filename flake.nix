{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs, ... }: {
    packages = builtins.mapAttrs (system: pkgs: {
      default = pkgs.callPackage ./package.nix {
        zig = pkgs.zig_0_17;
      };
      debug = self.packages.${system}.default.override {
        debugMode = true;
      };
    }) nixpkgs.legacyPackages;

    devShells = builtins.mapAttrs (system: pkgs: {
      default = pkgs.mkShell {
        packages = [
          pkgs.zig_0_17
          pkgs.zls_0_17
        ];
      };
    }) nixpkgs.legacyPackages;
  };
}
