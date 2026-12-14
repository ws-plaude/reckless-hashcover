{
  description = "Reckless hashcover plugin: mr() accounts over bwk";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.05";
    qt_static = { url = "github:pythcoiner/qt_static/6.6.3"; flake = false; };
    qt_src = { url = "github:qt/qtbase/v6.6.3"; flake = false; };
    qt_svg_src = { url = "github:qt/qtsvg/v6.6.3"; flake = false; };
    qontrol = { url = "github:pythcoiner/qontrol/dfc65d1"; flake = false; };
    rust-overlay = { url = "github:oxalica/rust-overlay"; inputs.nixpkgs.follows = "nixpkgs"; };
    # The crate's path dependencies, siblings of this repository. Unpublished: pinned to
    # the local checkouts' commits.
    bwk = { url = "git+file:///home/pyth/bwk?ref=signing_rework_hashcover"; flake = false; };
    bip377-shrincs = { url = "git+file:///home/pyth/bip377-shrincs?ref=shrincs"; flake = false; };
    rust-miniscript = { url = "git+file:///home/pyth/rust-miniscript?ref=hashcover"; flake = false; };
  };

  # The same pinned static Qt 6.6.3 toolchain as the Reckless release build. The package
  # installs one importable bundle at $out/hashcover.reckless.
  outputs = inputs@{ self, ... }: {
    packages.x86_64-linux = import ./nix/packages.nix {
      inherit inputs;
      src = self;
      pname = "reckless-hashcover";
    };
  };
}
