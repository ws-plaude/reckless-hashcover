# The pinned static Qt 6.6.3 toolchain of the Reckless release build, Linux only: the
# plugin links a Rust staticlib and the system's OpenSSL, and builds for Linux for now.
{ inputs }:
let
  inherit (inputs) nixpkgs qt_static qt_src qt_svg_src rust-overlay;
  pkgs = import nixpkgs {
    system = "x86_64-linux";
    overlays = [ rust-overlay.overlays.default ];
  };
  qtVersion = "6.6.3";
  linuxInputs = with pkgs; [
    zlib pcre2 double-conversion libb2 openssl libpng libjpeg sqlite
    glib fontconfig freetype harfbuzz dbus at-spi2-core libinput mtdev systemd
    xorg.libX11 xorg.libXext xorg.libXrender xorg.libXi xorg.libXcursor
    xorg.libXrandr xorg.libXinerama xorg.libXfixes xorg.libXcomposite
    xorg.libXdamage xorg.libxcb xorg.xcbutil xorg.xcbutilwm xorg.xcbutilimage
    xorg.xcbutilkeysyms xorg.xcbutilrenderutil xorg.xcbutilcursor
    xorg.libSM xorg.libICE libxkbcommon wayland wayland-protocols
    mesa libGL vulkan-headers vulkan-loader libdrm xorg.libxshmfence
  ];
  linuxBase = pkgs.callPackage "${qt_static}/nix/linux.nix" {
    qt6Source = qt_src;
    inherit qtVersion;
  };
  linuxSvg = (pkgs.callPackage "${qt_static}/nix/qtsvg-linux.nix" {
    qtSvgSource = qt_svg_src;
    qt6Linux = linuxBase;
    inherit qtVersion;
  }).overrideAttrs (old: { buildInputs = old.buildInputs ++ linuxInputs; });
  combine = qtbase: qtsvg: pkgs.callPackage "${qt_static}/nix/combine.nix" {
    inherit qtbase qtsvg;
  };
  # bwk's MSRV is above nixpkgs' rustc.
  rust = pkgs.rust-bin.stable.latest.minimal;
in {
  inherit pkgs linuxInputs qtVersion rust;
  targets = {
    linux = { qt = combine linuxBase linuxSvg; };
  };
}
