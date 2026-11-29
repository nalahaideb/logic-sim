/**
 * @file settingswindow.h
 * @brief The Settings page of the start menu.
 */

#ifndef SETTINGSWINDOW_H
#define SETTINGSWINDOW_H

#include <QDialog>

namespace Ui
{
    class SettingsWindow;
}

/**
 * @class SettingsWindow
 * @brief The Settings page of the start menu. Shown inside MainWindow's stacked widget.
 */
class SettingsWindow : public QDialog
{
    Q_OBJECT

public:
    explicit SettingsWindow(QWidget *parent = nullptr);
    ~SettingsWindow();

signals:
    /// OK pressed: MainWindow switches back to the home page.
    void go_back();

private slots:
    void on_settings_window_ok_button_clicked();

private:
    Ui::SettingsWindow * ui;
};

#endif // SETTINGSWINDOW_H
