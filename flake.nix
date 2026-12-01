{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs, ... }: {
    packages = builtins.mapAttrs (system: pkgs: {
      default = pkgs.callPackage ({ rustPlatform, debug ? false }:
        rustPlatform.buildRustPackage {
          name = "allup";
          buildMode = if debug then "debug" else "release";
          src = ./.;
          cargoLock.lockFile = ./Cargo.lock;
          nativeBuildInputs = [
            pkgs.pkg-config
          ];
          buildInputs = [
            pkgs.openssl
          ];
        }
      ) {};
      debug = self.packages.${system}.default.override { debug = true; };
    }) nixpkgs.legacyPackages;

    devShells = builtins.mapAttrs (system: pkgs: {
      default = pkgs.mkShell {
        packages = [
          pkgs.just
          pkgs.rustc
          pkgs.rust-analyzer
          pkgs.rustfmt
          pkgs.clippy
          pkgs.cargo
          pkgs.cargo-msrv
          pkgs.cargo-hack
          pkgs.cargo-audit
          pkgs.cargo-release
          pkgs.pkg-config
          pkgs.openssl
        ];
        shellHook = ''
          cargo --version
        '';
      };
    }) nixpkgs.legacyPackages;
  };
}
