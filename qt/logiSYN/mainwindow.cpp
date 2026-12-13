/**
 * @file mainwindow.cpp
 * @brief MainWindow: the start menu.
 */

#include "mainwindow.h"
#include "./ui_mainwindow.h"
#include "faceplate.h"
#include "infowindow.h"
#include "sandboxwindow.h"
#include "settingswindow.h"
#include <QApplication>
#include <QCloseEvent>

MainWindow::MainWindow(QWidget * parent)
    : QMainWindow(parent), ui(new Ui::MainWindow)
{
    ui->setupUi(this);
    faceplate::apply(this);     // molded plastic; the settings / info pages sit on it too

    //pages (reparented into the stacked widget below) and the sandbox, all owned by this window
    settings_page = new SettingsWindow;
    info_page = new InfoWindow;
    sandbox_page = new SandboxWindow(this);

    ui->stackedWidget->insertWidget(1, info_page);
    ui->stackedWidget->insertWidget(2, settings_page);

    //set to home page
    ui->stackedWidget->setCurrentIndex(0);

    //pages -> back to the home page
    QObject::connect(settings_page, &SettingsWindow::go_back, this,
                     [this] { ui->stackedWidget->setCurrentIndex(0); });
    QObject::connect(info_page, &InfoWindow::go_back, this,
                     [this] { ui->stackedWidget->setCurrentIndex(0); });
}

MainWindow::~MainWindow()
{
    delete ui;
}

void MainWindow::closeEvent(QCloseEvent * event)
{
    QMainWindow::closeEvent(event);
    if (event->isAccepted())
        QApplication::quit();
}

//main window vertical button layout func defs
void MainWindow::on_sandbox_button_clicked()
{
    sandbox_page->show_window();
}

void MainWindow::on_info_button_clicked()
{
    ui->stackedWidget->setCurrentIndex(1);
}

void MainWindow::on_settings_button_clicked()
{
    ui->stackedWidget->setCurrentIndex(2);
}

void MainWindow::on_quit_button_clicked()
{
    close();
}
