#cmake_minimum_required(VERSION 3.16)
cmake_minimum_required(VERSION 3.21)

project(logiSYN VERSION 0.1 LANGUAGES CXX)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# find_package(QT NAMES Qt6 Qt5 REQUIRED COMPONENTS Widgets)
# find_package(Qt${QT_VERSION_MAJOR} REQUIRED COMPONENTS Widgets)
# find_package(Qt6 REQUIRED COMPONENTS Qml)
# target_link_libraries(your_target PRIVATE Qt6::Qml)

find_package(Qt6 REQUIRED COMPONENTS Widgets Qml Quick QuickControls2)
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
)

if(${QT_VERSION_MAJOR} GREATER_EQUAL 6)
    qt_add_executable(logiSYN
        MANUAL_FINALIZATION
        ${PROJECT_SOURCES}
    )
# Define target properties for Android with Qt 6 as:
#    set_property(TARGET logiSYN APPEND PROPERTY QT_ANDROID_PACKAGE_SOURCE_DIR
#                 ${CMAKE_CURRENT_SOURCE_DIR}/android)
# For more information, see https://doc.qt.io/qt-6/qt-add-executable.html#target-creation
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
        )
    endif()
endif()
# target_link_libraries(logiSYN PRIVATE Qt${QT_VERSION_MAJOR}::Widgets)
# target_link_libraries(logiSYN PRIVATE Qt5::Core)
target_link_libraries(logiSYN PRIVATE
    Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2)

qt_add_qml_module(logiSYN
    URI logic_sim
    QML_FILES
        Sandbox.qml
    #SOURCES
    #RESOURCES
)

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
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
