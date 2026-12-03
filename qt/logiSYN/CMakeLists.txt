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

# ---------------------------------------------------------------------------
# logisyn_sandbox: the Sandbox window (QML module "logic_sim") and the C++ behind it.
# A static library so the app and the tests link exactly the same code.
# ---------------------------------------------------------------------------
qt_add_library(logisyn_sandbox STATIC)

qt_add_qml_module(logisyn_sandbox
    URI logic_sim
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/logic_sim   # = URI, so qmllint / qmlls find it
    QML_FILES
        Sandbox.qml         # the window: state, all logic (C++ calls into it), the board
        Part.qml            # one placed part / palette icon
        GatePalette.qml     # sidebar sections and tiles
        SettingsBox.qml     # selected part's settings
        ZoomBar.qml         # zoom controls
        SandboxToolbar.qml  # mode / editor buttons
        HelpPanel.qml       # "?" help: gestures and shortcuts
        HoverCard.qml       # hover info window (wires, complex parts)
        geometry.js         # wire routing maths
        parts.js            # part catalogue (pins, defaults)
    SOURCES
        sandboxwindow.h sandboxwindow.cpp
        simwrapper.h simwrapper.cpp
        gatewrapper.h gatewrapper.cpp
        lazyevaluator.h lazyevaluator.cpp
        customlibrary.h customlibrary.cpp
        input_wrapper.h
        component_wrapper.h
        storage_wrapper.h   # compatibility alias for component_wrapper.h
)

target_include_directories(logisyn_sandbox PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
    ${LOGICSIM_ROOT}/include
)
target_link_libraries(logisyn_sandbox PUBLIC
    Qt6::Core Qt6::Qml Qt6::Quick Qt6::QuickControls2
    logicsim_core   # core simulator library target
)
target_compile_definitions(logisyn_sandbox PRIVATE LOGISYN_DEFAULT_CIRCUITS_DIR="${LOGISYN_CIRCUITS_DIR}")

# ---------------------------------------------------------------------------
# logiSYN: the application (widget pages + main), links the sandbox module
# ---------------------------------------------------------------------------
qt_add_executable(logiSYN
    MANUAL_FINALIZATION
    main.cpp
    mainwindow.h mainwindow.cpp mainwindow.ui
    infowindow.h infowindow.cpp infowindow.ui
    settingswindow.h settingswindow.cpp settingswindow.ui
)

# logisyn_sandboxplugin = the static QML plugin of the module (imported in main.cpp)
target_link_libraries(logiSYN PRIVATE Qt6::Widgets logisyn_sandbox logisyn_sandboxplugin)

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

qt_finalize_executable(logiSYN)

if(LOGISYN_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
