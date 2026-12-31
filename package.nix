{ stdenv, zig, debugMode ? false, binName ? "allup" }:

let
  buildOpts = if debugMode then "" else "--release=safe";
in

stdenv.mkDerivation {
  name = binName;
  version = "2.0.0";
  src = ./.;
  nativeBuildInputs = [zig];

  buildPhase = ''
    runHook preBuild
    echo "zig build ${buildOpts}"
    zig build ${buildOpts}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    cp zig-out/bin/allup "$out/bin/${binName}"
    runHook postInstall
  '';
}
