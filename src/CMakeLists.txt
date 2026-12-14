add_library(hashcover SHARED
    AccountBackend.cpp
    AccountPage.cpp
    Common.cpp
    CreateWizard.cpp
    Instance.cpp
    KeyStore.cpp
    Module.cpp
    Plugin.cpp
    PluginStorage.cpp
    QrExchange.cpp
    SignerFlow.cpp
    Inert.h
    hashcover.json
)
add_dependencies(hashcover hashcover_rust)
set_target_properties(hashcover PROPERTIES
    OUTPUT_NAME hashcover
    AUTOMOC ON
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN ON
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/hashcover"
    LINK_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/exports.map"
)
target_compile_definitions(hashcover PRIVATE
    HASHCOVER_VERSION="${PROJECT_VERSION}"
)
target_include_directories(hashcover PRIVATE
    ${RECKLESS_SDK_DIR}
    ${QONTROL_INCLUDE_DIRS}
    ${HASHCOVER_CXX_DIR}
    ${CMAKE_CURRENT_SOURCE_DIR}
)
target_link_libraries(hashcover PRIVATE
    # Compile with Qt's usage requirements (includes, QT_NO_DEBUG) without linking Qt.
    $<COMPILE_ONLY:Qt6::Widgets>
    ${HASHCOVER_RUST_LIB}
    # The Electrum client's TLS: the system's OpenSSL, not the host's copy.
    ssl
    crypto
    pthread
    dl
    m
)
# Qt, qontrol and the SDK resolve against the host process at load time.
target_link_options(hashcover PRIVATE
    "-Wl,--allow-shlib-undefined"
    "-Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/exports.map"
    "-Wl,--exclude-libs,ALL"
    "$<$<CONFIG:Release>:-Wl,--strip-all>"
)

# ===== Bundle =====

set(HASHCOVER_TRANSLATIONS
    ${CMAKE_CURRENT_SOURCE_DIR}/i18n/reckless_en.lang
    ${CMAKE_CURRENT_SOURCE_DIR}/i18n/reckless_fr.lang
)
list(TRANSFORM HASHCOVER_TRANSLATIONS PREPEND "--translation=" OUTPUT_VARIABLE HASHCOVER_TRANSLATION_ARGS)
set(HASHCOVER_BUNDLE "${CMAKE_BINARY_DIR}/hashcover.reckless")
set(HASHCOVER_QT_VERSION "${Qt6Core_VERSION_MAJOR}.${Qt6Core_VERSION_MINOR}")
set(HASHCOVER_BUNDLE_SCRIPT "${PROJECT_SOURCE_DIR}/scripts/bundle.py")

# The manifest compatibility is read back from the built library's Qt metadata.
add_custom_command(
    OUTPUT ${HASHCOVER_BUNDLE}
    COMMAND Python3::Interpreter -I ${HASHCOVER_BUNDLE_SCRIPT}
            --metadata ${CMAKE_CURRENT_SOURCE_DIR}/hashcover.json
            --version ${PROJECT_VERSION}
            --library $<TARGET_FILE:hashcover>
            --iid ${RECKLESS_PLUGIN_IID}
            --qt-version ${HASHCOVER_QT_VERSION}
            --target-os linux
            ${HASHCOVER_TRANSLATION_ARGS}
            --output ${HASHCOVER_BUNDLE}
    DEPENDS
        hashcover
        $<TARGET_FILE:hashcover>
        ${HASHCOVER_BUNDLE_SCRIPT}
        ${CMAKE_CURRENT_SOURCE_DIR}/hashcover.json
        ${HASHCOVER_TRANSLATIONS}
    VERBATIM
)
add_custom_target(hashcover_bundle ALL DEPENDS ${HASHCOVER_BUNDLE})
install(FILES ${HASHCOVER_BUNDLE} DESTINATION .)
