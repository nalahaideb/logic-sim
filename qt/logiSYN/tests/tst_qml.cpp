// Runs every tests/qml/tst_*.qml (Qt Quick Test). The logic_sim module is a static
// library, so its QML plugin is imported here and `import logic_sim` just works.
#include <QtQml/qqmlextensionplugin.h>
#include <QtQuickTest/quicktest.h>

Q_IMPORT_QML_PLUGIN(logic_simPlugin)

QUICK_TEST_MAIN(logisyn_qml)
