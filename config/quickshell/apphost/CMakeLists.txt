# Build and install every app to ~/.local/bin/qs-<app> (+ its launcher entry):
#   cmake -B ~/.cache/qs-apps -S ~/.config/quickshell/apphost -DCMAKE_INSTALL_PREFIX=$HOME/.local
#   cmake --build ~/.cache/qs-apps && cmake --install ~/.cache/qs-apps
cmake_minimum_required(VERSION 3.21)
project(qs-apps LANGUAGES CXX)

find_package(Qt6 6.5 REQUIRED COMPONENTS Gui Qml Quick)
qt_standard_project_setup(REQUIRES 6.5)
include(GNUInstallDirs)

# quickshell/: each app's QML is quickshell/<app>/, loaded from disk at runtime.
get_filename_component(QS_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(APPS settings deaddrop almanac agentbay chat depot music reactor specter folio shard plot cortex)
# Apps that embed a browser engine (qs-music: Apple's MusicKit player).
set(WEB_APPS music)
find_package(Qt6 6.9 REQUIRED COMPONENTS WebEngineQuick)
# Apps that embed PDF engine (qs-folio).
set(PDF_APPS folio)
find_package(Qt6 6.5 REQUIRED COMPONENTS PdfQuick)

# Two URIs, two modules: Quickshell and Quickshell.Io.
qt_add_qml_module(qs_core URI Quickshell VERSION 1.0 STATIC
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/Quickshell
    SOURCES shim/qscore.h)
target_include_directories(qs_core PUBLIC shim)

qt_add_qml_module(qs_io URI Quickshell.Io VERSION 1.0 STATIC
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/Quickshell/Io
    SOURCES shim/qsio.h)
target_include_directories(qs_io PUBLIC shim)

foreach(app IN LISTS APPS)
    qt_add_executable(qs-${app} main.cpp)
    target_compile_definitions(qs-${app} PRIVATE QS_APP="${app}" QS_ROOT="${QS_ROOT}")
    target_link_libraries(qs-${app} PRIVATE Qt6::Gui Qt6::Quick qs_coreplugin qs_ioplugin)
    if(app IN_LIST WEB_APPS)
        target_compile_definitions(qs-${app} PRIVATE QS_WEBENGINE)
        target_link_libraries(qs-${app} PRIVATE Qt6::WebEngineQuick)
    endif()
    if(app IN_LIST PDF_APPS)
        target_link_libraries(qs-${app} PRIVATE Qt6::PdfQuick)
    endif()
    # The scanner would find the real Quickshell's qmldirs and try to link them;
    # the two plugins above are the only QML plugins an app needs.
    set_target_properties(qs-${app} PROPERTIES QT_QML_MODULE_NO_IMPORT_SCAN TRUE)
    install(TARGETS qs-${app})
    # The entry names the installed binary, so Exec is filled in here: @BIN@.
    set(BIN ${CMAKE_INSTALL_FULL_BINDIR}/qs-${app})
    configure_file(${QS_ROOT}/${app}/qs-${app}.desktop ${CMAKE_BINARY_DIR}/qs-${app}.desktop @ONLY)
    install(FILES ${CMAKE_BINARY_DIR}/qs-${app}.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
endforeach()
