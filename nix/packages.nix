{ inputs, src, pname }:
let
  tools = import ./toolchains.nix { inherit inputs; };
  inherit (tools) pkgs;
  bundle = import ./bundle.nix { inherit tools src; };
  # The crate's path dependencies resolve as siblings of this repository, as on disk.
  tree = pkgs.runCommand "${pname}-tree" { } ''
    mkdir -p $out
    cp -r ${src} $out/reckless-hashcover
    cp -r ${inputs.bwk} $out/bwk
    cp -r ${inputs.bip377-shrincs} $out/bip377-shrincs
    cp -r ${inputs.rust-miniscript} $out/rust-miniscript
  '';
  rustPlatform = pkgs.makeRustPlatform { cargo = tools.rust; rustc = tools.rust; };
  build = platform: target: pkgs.stdenv.mkDerivation ({
    inherit pname;
    version = "0.1.0";
    src = tree;
    sourceRoot = "${tree.name}/reckless-hashcover";
    # The sandbox has no network for cargo: vendor the lockfile's crates.
    cargoDeps = rustPlatform.importCargoLock {
      lockFile = src + "/rust/Cargo.lock";
      allowBuiltinFetchGit = true;
    };
    cargoRoot = "rust";
    # bindgenHook: libclang for the camera's V4L2 bindings.
    nativeBuildInputs = [
      pkgs.cmake pkgs.ninja pkgs.pkg-config pkgs.python3 tools.rust rustPlatform.cargoSetupHook
      rustPlatform.bindgenHook
    ];
    buildInputs = tools.linuxInputs;
    dontWrapQtApps = true;
    # The sandbox has no network for FetchContent either: vendor the pinned qontrol.
    postPatch = ''
      mkdir -p lib
      cp -r ${inputs.qontrol} lib/qontrol
      chmod -R u+w lib/qontrol
    '';
    cmakeFlags = [
      "-DCMAKE_BUILD_TYPE=Release"
      "-DCMAKE_PREFIX_PATH=${target.qt}"
      "-DHASHCOVER_CARGO_FLAGS=--offline"
    ];
  } // bundle {
    inherit platform target;
    plugin = "hashcover";
    metadata = "src/hashcover.json";
    translations = [ "src/i18n/reckless_en.lang" "src/i18n/reckless_fr.lang" ];
  });
  packages = builtins.mapAttrs build tools.targets;
in packages // { default = packages.linux; }
