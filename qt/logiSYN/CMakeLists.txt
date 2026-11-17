#cmake_minimum_required(VERSION 3.16)
cmake_minimum_required(VERSION 3.21)

project(logiSYN VERSION 0.1 LANGUAGES CXX)

set(LOGICSIM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "Core logicsim project root")

set(LOGICSIM_BUILD_TESTS OFF CACHE BOOL "" FORCE)


add_subdirectory(${LOGICSIM_ROOT} ${CMAKE_CURRENT_BINARY_DIR}/logicsim_core_build EXCLUDE_FROM_ALL)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 REQUIRED COMPONENTS Widgets Qml Quick QuickControls2)
find_package(Qt6 6.7 REQUIRED COMPONENTS Widgets Quick QuickWidgets)
find_package(Qt6 REQUIRED COMPONENTS Core)
find_package(Qt6 REQUIRED COMPONENTS Core)
qt_standard_project_setup(REQUIRES 6.5)

set(QT_VERSION_MAJOR ${Qt6_VERSION_MAJOR})
set(QT_VERSION ${Qt6_VERSION})

set(PROJECT_SOURCES
        main.cpp
        mainwindow.cpp
        mainwindow.h
        mainwindow.ui
        infowindow.h infowindow.cpp infowindow.ui
        settingswindow.h settingswindow.cpp settingswindow.ui
        sandboxwindow.h sandboxwindow.cpp

        #logic sim sources (wrappers only)
)

if(${QT_VERSION_MAJOR} GREATER_EQUAL 6)
    qt_add_executable(logiSYN
        MANUAL_FINALIZATION
        ${PROJECT_SOURCES}
    )

else()
    if(ANDROID)
        add_library(logiSYN SHARED
            ${PROJECT_SOURCES}
        )
# Define properties for Android with Qt 5 after find_package() calls as:
#    set(ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android")
    else()
        find_package(Qt5 REQUIRED COMPONENTS Core)

        add_executable(logiSYN
            ${PROJECT_SOURCES}
            infowindow.h infowindow.cpp infowindow.ui
            settingswindow.h settingswindow.cpp settingswindow.ui
            Sandbox.qml
            sandboxwindow.h sandboxwindow.cpp

            #logic simulator sources
            # logiSYN/include/
            # logiSYN/src/
        )
    endif()
endif()

target_link_libraries(logiSYN PRIVATE
    Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::QuickWidgets
    logicsim_core   #core simulator library target
)
target_link_libraries(logiSYN PRIVATE Qt6::Core)
target_link_libraries(logiSYN PRIVATE Qt6::Core)

target_include_directories(logiSYN PRIVATE ${LOGICSIM_ROOT}/include)

qt_add_qml_module(logiSYN
    URI logic_sim
    # SOURCES ../../src/Simulator.cpp
    # SOURCES ../../src/BuiltinGate.cpp ../../src/main.cpp ../../src/Clock.cpp ../../src/Module.cpp ../../src/EventQueue.cpp ../../src/Net.cpp ../../src/FlipFlop.cpp ../../src/Simulator.cpp ../../src/Gate.cpp ../../src/VcdWriter.cpp ../../src/Latch.cpp
    # SOURCES ../../include/BuiltinGate.h ../../include/Clock.h ../../include/Input.h ../../include/Latch.h ../../include/Event.h ../../include/Module.h ../../include/VcdWriter.h ../../include/EventQueue.h ../../include/FlipFlop.h ../../include/Net.h ../../include/Simulator.h ../../include/Gate.h ../../include/Types.h
    #SOURCES
    #RESOURCES
    QML_FILES
        Sandbox.qml
        SOURCES simwrapper.h simwrapper.cpp
        SOURCES gatewrapper.h gatewrapper.cpp
        SOURCES input_wrapper.h
        SOURCES storage_wrapper.h
        SOURCES lazyevaluator.h lazyevaluator.cpp
        SOURCES customlibrary.h customlibrary.cpp
)

# custom circuits are saved as <name>.json in this folder (created on first save).
# Override at run time with the LOGISYN_CIRCUITS_DIR environment variable (e.g. a Docker volume).
set(LOGISYN_CIRCUITS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/circuits" CACHE PATH "Default folder for custom circuit files")
target_compile_definitions(logiSYN PRIVATE LOGISYN_DEFAULT_CIRCUITS_DIR="${LOGISYN_CIRCUITS_DIR}")


if(${QT_VERSION} VERSION_LESS 6.1.0)
  set(BUNDLE_ID_OPTION MACOSX_BUNDLE_GUI_IDENTIFIER com.example.logiSYN)
endif()
set_target_properties(logiSYN PROPERTIES
    ${BUNDLE_ID_OPTION}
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

if(QT_VERSION_MAJOR EQUAL 6)
    qt_finalize_executable(logiSYN)
endif()
