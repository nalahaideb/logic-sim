#ifndef MAINWINDOW_H
#define MAINWINDOW_H

#include <QMainWindow>
#include "infowindow.h"
#include "settingswindow.h"
#include "sandboxwindow.h"

QT_BEGIN_NAMESPACE
namespace Ui
{
    class MainWindow;
}
QT_END_NAMESPACE

class MainWindow : public QMainWindow
{
    Q_OBJECT

public:
    MainWindow(QWidget *parent = nullptr);
    SettingsWindow * settings_page;
    InfoWindow * info_page;
    SandboxWindow * sandbox_page;
    ~MainWindow();

signals:
    void on_sandbox_button_clicked();

private slots:
    void on_info_button_clicked();
    void on_settings_button_clicked();
    void on_quit_button_clicked();

private:
    Ui::MainWindow * ui;
};
#endif // MAINWINDOW_H
