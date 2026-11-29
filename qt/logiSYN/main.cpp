/**
 * @file main.cpp
 * @brief Application entry point: starts the start menu (MainWindow).
 */

#include "mainwindow.h"

#include <QApplication>
#include <QtQml/qqmlextensionplugin.h>

// the Sandbox QML module ("logic_sim") is a static library: register its plugin
Q_IMPORT_QML_PLUGIN(logic_simPlugin)

int main(int argc, char *argv[])
{
    QApplication a(argc, argv);
    MainWindow w;
    w.show();
    return a.exec();
}
