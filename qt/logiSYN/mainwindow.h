/**
 * @file mainwindow.h
 * @brief The start menu.
 */

#ifndef MAINWINDOW_H
#define MAINWINDOW_H

#include <QMainWindow>

class InfoWindow;
class SettingsWindow;
class SandboxWindow;

QT_BEGIN_NAMESPACE
namespace Ui
{
    class MainWindow;
}
QT_END_NAMESPACE

/**
 * @class MainWindow
 * @brief The start menu (Sandbox / Info / Settings / Quit).
 *
 * Owns the pages and the SandboxWindow, so closing it shuts the whole app down,
 * including an open Sandbox or custom circuit editor window.
 */
class MainWindow : public QMainWindow
{
    Q_OBJECT

public:
    explicit MainWindow(QWidget * parent = nullptr);
    ~MainWindow() override;

protected:
    /// Closing the menu (or Quit) quits the app, not just this window.
    void closeEvent(QCloseEvent * event) override;

private slots:
    //auto-connected to the buttons in mainwindow.ui (on_<object name>_clicked)
    void on_sandbox_button_clicked();
    void on_info_button_clicked();
    void on_settings_button_clicked();
    void on_quit_button_clicked();

private:
    Ui::MainWindow * ui;
    SettingsWindow * settings_page;
    InfoWindow * info_page;
    SandboxWindow * sandbox_page;
};
#endif // MAINWINDOW_H
