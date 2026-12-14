# Packs the plugin bundle once every fixup has seen the loose native library.
#
# A ZIP hides the library's ELF/PE/Mach-O contents from the stdenv fixups and its store
# paths from Nix's reference scan. nix/bundle.nix therefore installs the library loose
# under $out/$bundleStage and sources this file from preFixup. preFixup runs after every
# setup hook has registered itself, so packRecklessBundle is the last postFixupHooks entry:
# it runs after the fixupOutput hooks (strip, RPATH shrinking, tmpdir audit, DLL
# linking), after the postFixup attribute (runHook runs it before the hook array) and
# after hooks such as autoPatchelfPostFixup.
#
# The roots helpers run in a command substitution behind `|| exit 1`, where errexit is
# off: every tool step checks its own status.

recklessBundleFail() {
    echo "bundle: $*" >&2
    exit 1
}

# Store path a path lies in, e.g. /nix/store/<hash>-openssl-3.4.3, without following links.
recklessStoreRoot() {
    local path="$1"
    [[ "$path" == "$NIX_STORE"/* ]] || recklessBundleFail "$1 is outside $NIX_STORE"
    path=${path#"$NIX_STORE"/}
    echo "$NIX_STORE/${path%%/*}"
}

# Both the store path that names a library (a RUNPATH or provider directory, possibly a
# symlink join) and the one holding the file it resolves to: the loader needs both.
recklessProviderRoots() {
    local file="$1" resolved
    recklessStoreRoot "$file"
    resolved=$(realpath "$file") || recklessBundleFail "cannot resolve $file"
    recklessStoreRoot "$resolved"
}

# The host provides Qt: a plugin needing its own Qt library would load a second Qt.
recklessRefuseOwnQt() {
    case "${1,,}" in
        libqt[0-9]* | qt[0-9]* | */qt*.framework/*)
            recklessBundleFail "the library needs $1; Qt comes from the Reckless process" ;;
    esac
}

# ELF: every DT_NEEDED entry resolves through the fixed-up RUNPATH, as the loader does.
# The ld-wrapper puts the glibc, gcc-lib and other -L store directories in RUNPATH and
# patchelf --shrink-rpath only drops directories that provide nothing.
recklessElfRoots() {
    local library="$1" rpath needed dir found
    local -a dirs
    rpath=$(patchelf --print-rpath "$library") || recklessBundleFail "patchelf --print-rpath $library failed"
    IFS=: read -ra dirs <<< "$rpath"
    for dir in "${dirs[@]}"; do
        if [[ "$dir" != "$NIX_STORE"/* || "$dir" == "$out" || "$dir" == "$out"/* ]]; then
            recklessBundleFail "RUNPATH entry $dir of $library is not a dependency store path"
        fi
    done
    needed=$(patchelf --print-needed "$library") || recklessBundleFail "patchelf --print-needed $library failed"
    [ -n "$needed" ] || recklessBundleFail "$library has no DT_NEEDED entry"
    for needed in $needed; do
        recklessRefuseOwnQt "$needed"
        found=
        for dir in "${dirs[@]}"; do
            if [ -e "$dir/$needed" ]; then
                found="$dir/$needed"
                break
            fi
        done
        [ -n "$found" ] || recklessBundleFail "no RUNPATH entry of $library provides $needed"
        echo "bundle: $needed: $found" >&2
        recklessProviderRoots "$found"
    done
}

# DLLs Windows itself provides, as PE import names are compared: case-insensitively.
recklessWindowsSystemDll() {
    case "${1,,}" in
        api-ms-win-*.dll | ext-ms-*.dll) return 0 ;;
        advapi32.dll | bcrypt.dll | bcryptprimitives.dll | crypt32.dll | gdi32.dll | \
            iphlpapi.dll | kernel32.dll | msvcrt.dll | ncrypt.dll | ntdll.dll | ole32.dll | \
            oleaut32.dll | secur32.dll | shell32.dll | ucrtbase.dll | user32.dll | \
            userenv.dll | ws2_32.dll) return 0 ;;
    esac
    return 1
}

# A provider file named like the import, compared case-insensitively.
recklessDllProvider() {
    local dll="${1,,}" folders="${LINK_DLL_FOLDERS-}" dir file name
    for dir in ${bundleDllProviders-} ${folders//:/ }; do
        for file in "$dir"/*; do
            name=${file##*/}
            if [ -f "$file" ] && [ "${name,,}" = "$dll" ]; then
                echo "$file"
                return 0
            fi
        done
    done
    return 1
}

# PE: imports resolve by name in the Reckless process. reckless.exe is the host. A DLL found
# in a toolchain or build input provider directory (bundleDllProviders, LINK_DLL_FOLDERS)
# is a runtime DLL the bundle does not carry: Windows only finds it already loaded in
# Reckless or next to reckless.exe. Its store roots are kept so the deployment can be traced,
# and its own imports are followed. Windows system DLLs come from the OS. Any other
# import fails the build.
recklessPeRoots() {
    local -a queue=("$1")
    local -A seen=()
    local file dump imports dll provider
    while [ ${#queue[@]} -gt 0 ]; do
        file=${queue[0]}
        queue=("${queue[@]:1}")
        dump=$("$OBJDUMP" -p "$file") || recklessBundleFail "$OBJDUMP -p $file failed"
        imports=$(sed -n 's/.*DLL Name: \(.*\)/\1/p' <<< "$dump" | sort -u)
        [ -n "$imports" ] || recklessBundleFail "$file has no DLL import"
        for dll in $imports; do
            [ -z "${seen[${dll,,}]+x}" ] || continue
            seen[${dll,,}]=1
            recklessRefuseOwnQt "$dll"
            if [ "${dll,,}" = reckless.exe ]; then
                echo "bundle: $dll: host" >&2
            elif provider=$(recklessDllProvider "$dll"); then
                echo "bundle: $dll: $provider" >&2
                recklessProviderRoots "$provider"
                queue+=("$provider")
            elif recklessWindowsSystemDll "$dll"; then
                echo "bundle: $dll: Windows system DLL" >&2
            else
                recklessBundleFail "$file imports $dll, which no provider, the host or Windows provides"
            fi
        done
    done
}

# Mach-O: the host provides Qt and qontrol through dynamic_lookup. Every library load
# must name a macOS system library; a store path or an rpath does not exist on the Mac.
recklessMachORoots() {
    local headers commands name
    headers=$("$bundleObjdump" --macho --private-headers "$1") \
        || recklessBundleFail "$bundleObjdump --macho --private-headers $1 failed"
    commands=$(awk '
        $1 == "cmd" { cmd = $2 }
        $1 == "name" && cmd ~ /^LC_(LOAD|LOAD_WEAK|REEXPORT|LAZY_LOAD|LOAD_UPWARD)_DYLIB$/ { print $2 }
        $1 == "path" && cmd == "LC_RPATH" { print "LC_RPATH:" $2 }' <<< "$headers")
    [ -n "$commands" ] || recklessBundleFail "$1 loads no library"
    for name in $commands; do
        recklessRefuseOwnQt "$name"
        case "$name" in
            /usr/lib/* | /System/Library/*) echo "bundle: $name: macOS system" >&2 ;;
            *) recklessBundleFail "$1 loads $name, which is not a macOS system library" ;;
        esac
    done
}

# The first bytes of the format bundleTargetOs expects: ELF, PE (MZ) or thin 64-bit Mach-O.
recklessCheckFormat() {
    local magic expected
    magic=$(od -An -tx1 -N4 "$1") || recklessBundleFail "cannot read $1"
    magic=${magic//[[:space:]]/}
    case "$bundleTargetOs" in
        linux) expected=7f454c46 ;;
        windows) expected=4d5a ;;
        macos) expected=cffaedfe ;;
        *) recklessBundleFail "unknown target OS $bundleTargetOs" ;;
    esac
    [[ "$magic" == "$expected"* ]] || recklessBundleFail "$1 is not a $bundleTargetOs library"
}

packRecklessBundle() {
    local stage="$out/$bundleStage"
    local library="$out/$bundleStage/$bundleLibrary"
    local roots translation contents expected
    local -a translations=()
    [ -f "$library" ] || recklessBundleFail "missing staged library $library"
    recklessCheckFormat "$library"
    # The host's static Qt must not be referenced: no store path of it in the library.
    if grep -q -a -F "${bundleHostQt#"$NIX_STORE"/}" "$library"; then
        recklessBundleFail "$library references the host Qt $bundleHostQt"
    fi

    case "$bundleTargetOs" in
        linux) roots=$(recklessElfRoots "$library") || exit 1 ;;
        windows) roots=$(recklessPeRoots "$library") || exit 1 ;;
        macos) roots=$(recklessMachORoots "$library") || exit 1 ;;
    esac
    # A plain file Nix scans for references: the ZIP hides the library's store paths.
    mkdir -p "$out/nix-support"
    if [ -n "$roots" ]; then
        LC_ALL=C sort -u <<< "$roots" > "$out/nix-support/runtime-dependencies"
    else
        : > "$out/nix-support/runtime-dependencies"
    fi

    for translation in ${bundleTranslations-}; do
        translations+=("--translation=$translation")
    done
    python3 -I "$bundleScript" --metadata "$bundleMetadata" --version "$version" \
        --library "$library" --iid "$bundleIid" --qt-version "$bundleQtVersion" \
        --target-os "$bundleTargetOs" "${translations[@]}" --output "$out/$bundleName"

    # Only the bundle is installable: no loose library or metadata stays behind.
    rm -rf "$stage"
    contents=$(cd "$out" && find . -mindepth 1 | LC_ALL=C sort)
    expected=$(printf '%s\n' "./$bundleName" ./nix-support ./nix-support/runtime-dependencies \
        | LC_ALL=C sort)
    [ "$contents" = "$expected" ] || recklessBundleFail "unexpected files in $out: $contents"
}

postFixupHooks+=(packRecklessBundle)
