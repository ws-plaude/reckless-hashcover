set shell := ["bash", "-euo", "pipefail", "-c"]

default:
    @just --list

clean:
    rm -rf build build-local result compile_commands.json

# The reproducible bundle, $out/hashcover.reckless, then a local configure for tooling.
build:
    nix --extra-experimental-features "nix-command flakes" build .#linux
    cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
    cp build-local/compile_commands.json ./compile_commands.json

build-local:
    cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
    cmake --build build-local -j
    cp build-local/compile_commands.json ./compile_commands.json

# Copy the built bundle to a chosen folder; import it from Reckless's Settings plugin area.
install dest:
    cmake --install build-local --prefix "{{dest}}"

# Build then copy the bundle.
bi dest: build-local (install dest)

# Check the vendored SDK against the Reckless checkout it was captured from.
verify-sdk reckless:
    python3 scripts/verify_sdk.py "{{reckless}}"

# The Rust crate's checks; the hashcover-node tests need HASHCOVER_BITCOIND.
test:
    cd rust && cargo fmt --check
    cd rust && cargo clippy --locked --all-targets -- -D warnings
    cd rust && cargo test --locked --release -- --include-ignored

lint: build-local
    clang-format --dry-run --Werror src/*.cpp src/*.h
    clang-tidy -p build-local --quiet src/*.cpp
