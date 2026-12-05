/**
 * @file main.cpp
 * @brief Application entry point: starts the start menu (MainWindow).
 */

#include "mainwindow.h"

#include <QApplication>
#include <QtQml/qqmlextensionplugin.h>

// the Sandbox QML module ("logic_sim") is a static library: register its plugin
Q_IMPORT_QML_PLUGIN(logic_simPlugin)

#ifndef LOGISYN_VERSION
#define LOGISYN_VERSION "dev"
#endif

int main(int argc, char *argv[])
{
    QApplication a(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("logiSYN"));
    QCoreApplication::setApplicationVersion(QStringLiteral(LOGISYN_VERSION));

    MainWindow w;
    // the version in the title tells testers' bug reports apart
    w.setWindowTitle(QStringLiteral("logiSYN %1").arg(QCoreApplication::applicationVersion()));
    w.show();
    return a.exec();
}
