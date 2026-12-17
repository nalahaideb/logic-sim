cmake_minimum_required(VERSION 3.21)

project(logiSYN VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ---------------------------------------------------------------------------
# Core simulator (repository root): built as the logicsim_core library
# ---------------------------------------------------------------------------
set(LOGICSIM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "Core logicsim project root")
set(LOGICSIM_BUILD_TESTS OFF CACHE BOOL "" FORCE)
add_subdirectory(${LOGICSIM_ROOT} ${CMAKE_CURRENT_BINARY_DIR}/logicsim_core_build EXCLUDE_FROM_ALL)

# Qt code generators only for the frontend below (set after the core so its targets don't get them)
set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.7 REQUIRED COMPONENTS Core Widgets Qml Quick QuickControls2)
qt_standard_project_setup(REQUIRES 6.7)

option(LOGISYN_BUILD_TESTS "Build the logiSYN frontend tests (run them with ctest)" OFF)

# custom circuits are saved as <name>.json in this folder (created on first save).
# Override at run time with the LOGISYN_CIRCUITS_DIR environment variable (e.g. a Docker volume).
set(LOGISYN_CIRCUITS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/circuits" CACHE PATH "Default folder for custom circuit files")

# Portable (packaged) builds save circuits in a circuits/ folder next to the executable,
# or next to the .AppImage file when run from an AppImage, instead of LOGISYN_CIRCUITS_DIR.
option(LOGISYN_PORTABLE "Save circuits next to the executable / AppImage (for packaged releases)" OFF)

# Version shown in the window title. packaging/make-appimage.sh passes the release tag;
# otherwise it is taken from `git describe` (e.g. v0.3.0-4-gabc1234-dirty), or "dev" without git.
if(NOT LOGISYN_VERSION)
    find_package(Git QUIET)
    if(GIT_FOUND)
        execute_process(
            COMMAND ${GIT_EXECUTABLE} describe --tags --always --dirty
            WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
            OUTPUT_VARIABLE _logisyn_git_version
            OUTPUT_STRIP_TRAILING_WHITESPACE
            ERROR_QUIET)
    endif()
    if(NOT _logisyn_git_version)
        set(_logisyn_git_version "dev")
    endif()
    # not cached: re-read on every configure so it follows new commits
    set(LOGISYN_VERSION "${_logisyn_git_version}")
endif()
message(STATUS "logiSYN version: ${LOGISYN_VERSION}")

# ---------------------------------------------------------------------------
# logisyn_sandbox: the Sandbox window (QML module "logic_sim") and the C++ behind it.
# A static library so the app and the tests link exactly the same code.
# ---------------------------------------------------------------------------
qt_add_library(logisyn_sandbox STATIC)

# Theme.qml: every color / text size / timing of the UI, one shared instance
set_source_files_properties(Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(logisyn_sandbox
    URI logic_sim
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/logic_sim   # = URI, so qmllint / qmlls find it
    QML_FILES
        Sandbox.qml         # the window: state, all logic (C++ calls into it), the board
        Part.qml            # one placed part / palette icon (state, mouse, pins)
        GateSymbol.qml      # drawable: simple gate symbol
        BoxSymbol.qml       # drawable: complex part box
        TerminalSymbol.qml  # drawable: the old INPUT / OUTPUT box (unused unless Theme points at it)
        BrushedSteel.qml    # drawable: steel surface of panels and plates
        MoldedPlastic.qml  # drawable: plastic surface of the sidebar, help, hover card
        PanelShadow.qml     # drawable: shadow of a raised plastic panel
        MetalPanel.qml      # INPUT / OUTPUT plate (used by the two below)
        SwitchPanel.qml     # drawable: INPUT (metal panel, toggle switches)
        LampPanel.qml       # drawable: OUTPUT (metal panel, red glass lamps)
        SelectionRing.qml   # drawable: selected part indicator
        KeyCap.qml          # drawable: button face (ivory keycap)
        GridLayer.qml       # drawable: board background (canvas layer)
        WireLayer.qml       # drawable: wires, junctions, bus labels (canvas layer)
        GatePalette.qml     # sidebar: selector dial, tiles, scroll wheel
        SelectorDial.qml    # sidebar: the gate group knob (simple / complex / custom)
        ScrollWheel.qml     # sidebar: the thumbwheel that scrolls the tiles
        SettingsBox.qml     # selected part's settings
        ZoomBar.qml         # zoom controls
        Fader.qml           # vertical slider drawn as a synth fader (the zoom bar's)
        Theme.qml           # colors, text sizes, animation timings (singleton)
        SandboxToolbar.qml  # mode / editor buttons
        KeyButton.qml       # push button (behavior; looks like Theme.buttonFace)
        HoverCard.qml       # hover info window (complex parts)
        Oscilloscope.qml    # wire inspector (hover a wire)
        SegmentDisplay.qml  # drawable: segment-display text (the oscilloscope's screen)
        DigitSymbol.qml     # drawable: the 8-segment display part (DISPLAY)
        geometry.js         # wire routing maths
        surfaces.js         # repeating steel / plastic textures for canvases
        parts.js            # part catalog (pins, defaults)
    SOURCES
        sandboxwindow.h sandboxwindow.cpp
        simwrapper.h simwrapper.cpp
        gatewrapper.h gatewrapper.cpp
        lazyevaluator.h lazyevaluator.cpp
        customlibrary.h customlibrary.cpp
        truthtable.h truthtable.cpp     # custom circuits as lookup tables (QThreadPool build)
        input_wrapper.h
        component_wrapper.h
)

target_include_directories(logisyn_sandbox PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
    ${LOGICSIM_ROOT}/include
)
target_link_libraries(logisyn_sandbox PUBLIC
    Qt6::Core Qt6::Qml Qt6::Quick Qt6::QuickControls2
    logicsim_core   # core simulator library target
)
target_compile_definitions(logisyn_sandbox PRIVATE
    LOGISYN_DEFAULT_CIRCUITS_DIR="${LOGISYN_CIRCUITS_DIR}"
    $<$<BOOL:${LOGISYN_PORTABLE}>:LOGISYN_PORTABLE>
)

# ---------------------------------------------------------------------------
# logiSYN: the application (widget pages + main), links the sandbox module
# ---------------------------------------------------------------------------
qt_add_executable(logiSYN
    MANUAL_FINALIZATION
    main.cpp
    mainwindow.h mainwindow.cpp mainwindow.ui
    keybutton.h keybutton.cpp
    faceplate.h faceplate.cpp
    infowindow.h infowindow.cpp infowindow.ui
    settingswindow.h settingswindow.cpp settingswindow.ui
)

# logisyn_sandboxplugin = the static QML plugin of the module (imported in main.cpp)
target_link_libraries(logiSYN PRIVATE Qt6::Widgets logisyn_sandbox logisyn_sandboxplugin)
target_compile_definitions(logiSYN PRIVATE LOGISYN_VERSION="${LOGISYN_VERSION}")

set_target_properties(logiSYN PROPERTIES
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

include(GNUInstallDirs)
install(TARGETS logiSYN
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

# launcher entry + icon (linuxdeploy reads them from here when building the AppImage)
if(UNIX AND NOT APPLE)
    install(FILES packaging/logisyn.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES packaging/logisyn.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/256x256/apps)
endif()

qt_finalize_executable(logiSYN)

if(LOGISYN_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
