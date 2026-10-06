#ifndef SETTINGSWINDOW_H
#define SETTINGSWINDOW_H

#include <QDialog>

namespace Ui
{
    class SettingsWindow;
}

class SettingsWindow : public QDialog
{
    Q_OBJECT

public:
    explicit SettingsWindow(QWidget *parent = nullptr);
    ~SettingsWindow();

signals:
    void go_back();

private slots:
    void on_settings_window_ok_button_clicked();

private:
    Ui::SettingsWindow * ui;
};

#endif // SETTINGSWINDOW_H
