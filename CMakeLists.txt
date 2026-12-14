cmake_minimum_required(VERSION 3.27)
project(reckless_hashcover VERSION 0.1.0 LANGUAGES CXX)

# The hashcover plugin: mr() accounts over bwk built with its hashcover feature, which
# the host is not. One library linking its own Rust staticlib, every symbol but the Qt
# plugin entry points kept local so its bwk never meets the host's. Qt, qontrol and the
# SDK resolve against the host at load time.

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

if(NOT CMAKE_SYSTEM_NAME STREQUAL "Linux")
    message(FATAL_ERROR "The hashcover plugin builds for Linux only for now")
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets)
find_package(Python3 REQUIRED COMPONENTS Interpreter)

set(RECKLESS_SDK_DIR "${CMAKE_CURRENT_SOURCE_DIR}/sdk/include/src")

file(STRINGS "${RECKLESS_SDK_DIR}/interfaces/module.h" RECKLESS_IID_DEFINE REGEX "^#define RECKLESS_IPlugin_IID ")
string(REGEX REPLACE "^#define RECKLESS_IPlugin_IID \"([^\"]+)\"$" "\\1" RECKLESS_PLUGIN_IID "${RECKLESS_IID_DEFINE}")

# qontrol framework. The plugin builds against its headers but does NOT link or
# build it: the host binary statically links qontrol and provides its symbols at
# load time. Prefer a vendored copy, otherwise fetch the same pinned commit the host
# uses. Only the source is populated (SOURCE_SUBDIR points at a non-existent dir) so
# qontrol's own CMake, tests, and Qt6::Test dependency are never configured.
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/lib/qontrol/include/Qontrol")
    set(QONTROL_DIR "${CMAKE_CURRENT_SOURCE_DIR}/lib/qontrol")
else()
    include(FetchContent)
    FetchContent_Declare(
        qontrol_src
        GIT_REPOSITORY https://github.com/pythcoiner/qontrol.git
        GIT_TAG dfc65d17ddb7e04f242cc53cedc59c06f0a7700e
        SOURCE_SUBDIR _headers_only_no_build
    )
    FetchContent_MakeAvailable(qontrol_src)
    set(QONTROL_DIR "${qontrol_src_SOURCE_DIR}")
endif()

set(QONTROL_INCLUDE_DIRS "${QONTROL_DIR}/include" "${QONTROL_DIR}/src")

# ===== Rust =====

set(HASHCOVER_RUST_DIR "${CMAKE_CURRENT_SOURCE_DIR}/rust")
set(HASHCOVER_CARGO_TARGET_DIR "${CMAKE_CURRENT_BINARY_DIR}/cargo" CACHE PATH
    "The cargo target directory of the plugin's Rust crate")
set(HASHCOVER_CARGO_FLAGS "" CACHE STRING "Extra cargo build flags, --offline in a sandbox")
set(HASHCOVER_RUST_LIB "${HASHCOVER_CARGO_TARGET_DIR}/release/libreckless_hashcover.a")
set(HASHCOVER_CXX_DIR "${CMAKE_CURRENT_BINARY_DIR}/cxx")
set(HASHCOVER_BRIDGE_HEADER "${HASHCOVER_CXX_DIR}/hashcover/lib.rs.h")
set(HASHCOVER_CXX_RUNTIME "${HASHCOVER_CXX_DIR}/rust/cxx.h")
file(GLOB HASHCOVER_RUST_SOURCES CONFIGURE_DEPENDS "${HASHCOVER_RUST_DIR}/src/*.rs")
separate_arguments(HASHCOVER_CARGO_FLAG_LIST UNIX_COMMAND "${HASHCOVER_CARGO_FLAGS}")

# cxx-build leaves the generated bridge under OUT_DIR/cxxbridge: copied out by the
# script so the C++ side includes it as <hashcover/lib.rs.h>.
add_custom_command(
    OUTPUT ${HASHCOVER_RUST_LIB} ${HASHCOVER_BRIDGE_HEADER} ${HASHCOVER_CXX_RUNTIME}
    COMMAND ${Python3_EXECUTABLE} -I ${CMAKE_CURRENT_SOURCE_DIR}/scripts/build_rust.py
            ${HASHCOVER_RUST_DIR}/Cargo.toml ${HASHCOVER_CARGO_TARGET_DIR} ${HASHCOVER_CXX_DIR}
            ${HASHCOVER_CARGO_FLAG_LIST}
    DEPENDS ${HASHCOVER_RUST_SOURCES} ${HASHCOVER_RUST_DIR}/Cargo.toml
            ${HASHCOVER_RUST_DIR}/Cargo.lock ${HASHCOVER_RUST_DIR}/build.rs
            ${CMAKE_CURRENT_SOURCE_DIR}/scripts/build_rust.py
    WORKING_DIRECTORY ${HASHCOVER_RUST_DIR}
    USES_TERMINAL
    VERBATIM
)
add_custom_target(hashcover_rust DEPENDS ${HASHCOVER_RUST_LIB} ${HASHCOVER_BRIDGE_HEADER})

add_subdirectory(src)
