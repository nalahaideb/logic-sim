/**
 * @file settingswindow.cpp
 * @brief SettingsWindow: the Settings page.
 */

#include "settingswindow.h"
#include "ui_settingswindow.h"

SettingsWindow::SettingsWindow(QWidget *parent)
    : QDialog(parent)
    , ui(new Ui::SettingsWindow)
{
    ui->setupUi(this);
}

SettingsWindow::~SettingsWindow()
{
    delete ui;
}

void SettingsWindow::on_settings_window_ok_button_clicked()
{
    emit go_back();
}

