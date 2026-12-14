# Derivation attributes that build the plugin library, let the stdenv fixups process it
# loose, then pack the one importable bundle with scripts/bundle.py (nix/bundle-hook.sh).
# The output is $out/<plugin>.reckless and $out/nix-support/runtime-dependencies, which keeps
# the library's runtime store paths alive: Nix cannot see them inside the ZIP.
{ tools, src }:
{ platform, target, plugin, metadata, translations ? [ ] }:
let
  inherit (tools) pkgs mingw;
  inherit (pkgs) lib;
  windows = platform == "windows";
  apple = target ? arch;
  targetOs = if windows then "windows" else if apple then "macos" else "linux";
  library = "lib${plugin}" + { linux = ".so"; windows = ".dll"; macos = ".dylib"; }.${targetOs};
  stage = if windows then "bin" else "lib";
  # The IID CMake reads from the vendored SDK.
  iids = builtins.filter (match: match != null)
    (map (builtins.match "#define RECKLESS_IPlugin_IID \"([^\"]+)\"")
      (lib.splitString "\n" (builtins.readFile (src + "/sdk/include/src/interfaces/module.h"))));
in
assert lib.assertMsg (builtins.length iids == 1) "module.h must define RECKLESS_IPlugin_IID once";
{
  # The library target only: the CMake bundle target would zip it before the fixups.
  ninjaFlags = [ plugin ];
  installPhase = ''
    runHook preInstall
    install -Dm755 ${plugin}/${library} "$out/${stage}/${library}"
    runHook postInstall
  '';
  preFixup = ''
    source ${./bundle-hook.sh}
  '';
  bundleName = "${plugin}.reckless";
  bundleLibrary = library;
  bundleStage = stage;
  bundleTargetOs = targetOs;
  bundleScript = "${src}/scripts/bundle.py";
  bundleMetadata = "${src}/${metadata}";
  bundleTranslations = map (path: "${src}/${path}") translations;
  bundleIid = builtins.head (builtins.head iids);
  bundleQtVersion = lib.versions.majorMinor tools.qtVersion;
  # The static Qt is the host's: the hook fails if the loose library names this store path
  # or needs a Qt library of its own.
  bundleHostQt = "${target.qt}";
} // lib.optionalAttrs windows {
  # Where the MinGW C++ runtime and thread DLLs live: libstdc++-6.dll, libgcc_s_seh-1.dll,
  # libmcfgthread-1.dll. The build inputs' lib and bin directories (pthreads) are searched
  # through win-dll-link's LINK_DLL_FOLDERS.
  bundleDllProviders = [
    "${mingw.stdenv.cc.cc.lib}/${mingw.stdenv.hostPlatform.config}/lib"
    "${mingw.windows.mcfgthreads}/bin"
  ];
} // lib.optionalAttrs apple {
  bundleObjdump = "${tools.llvm.llvm}/bin/llvm-objdump";
}
