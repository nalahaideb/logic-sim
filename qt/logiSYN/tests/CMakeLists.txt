# logiSYN frontend tests. Enable with -DLOGISYN_BUILD_TESTS=ON, run with ctest.
# Every test runs offscreen (no display needed).
find_package(Qt6 REQUIRED COMPONENTS Test QuickTest Widgets)

set(LOGISYN_TEST_ENV "QT_QPA_PLATFORM=offscreen;QT_FORCE_STDERR_LOGGING=1")

function(logisyn_add_test name)
    qt_add_executable(${name} ${ARGN})
    target_link_libraries(${name} PRIVATE Qt6::Test logisyn_sandbox logisyn_sandboxplugin)
    add_test(NAME ${name} COMMAND ${name})
    set_tests_properties(${name} PROPERTIES ENVIRONMENT "${LOGISYN_TEST_ENV}" TIMEOUT 120)
endfunction()

# C++: simulator wrapper vs preview evaluator, custom circuit library
logisyn_add_test(tst_components tst_components.cpp)
logisyn_add_test(tst_customlibrary tst_customlibrary.cpp)
logisyn_add_test(tst_truthtable tst_truthtable.cpp)

# C++: the real SandboxWindow + MainWindow driving both Sandbox.qml windows
logisyn_add_test(tst_integration tst_integration.cpp
    ../mainwindow.h ../mainwindow.cpp ../mainwindow.ui
    ../keybutton.h ../keybutton.cpp
    ../faceplate.h ../faceplate.cpp
    ../infowindow.h ../infowindow.cpp ../infowindow.ui
    ../settingswindow.h ../settingswindow.cpp ../settingswindow.ui)
target_link_libraries(tst_integration PRIVATE Qt6::Widgets)
set_target_properties(tst_integration PROPERTIES AUTOUIC_SEARCH_PATHS ${CMAKE_CURRENT_SOURCE_DIR}/..)

# QML: Qt Quick Test cases in qml/ (tst_*.qml), against the Sandbox type of the logic_sim module
logisyn_add_test(tst_qml tst_qml.cpp)
target_link_libraries(tst_qml PRIVATE Qt6::QuickTest)
target_compile_definitions(tst_qml PRIVATE QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml")
