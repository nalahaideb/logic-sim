#include "mainwindow.h"
#include "./ui_mainwindow.h"
#include "settingswindow.h"
#include "infowindow.h"
#include <QDebug>
#include <iostream>
// QObject::connect(sender,
//                  &Sender::eventPerformed,
//                  receiver,
//                  &Receiver::on_eventPerformed);
MainWindow::MainWindow(QWidget *parent)
    : QMainWindow(parent), ui(new Ui::MainWindow)
{
    ui->setupUi(this);

    //add ptr to pages
    SettingsWindow * settings_page = new SettingsWindow;
    InfoWindow * info_page = new InfoWindow;

    //add pages for buttons
    ui->stackedWidget->insertWidget(1, info_page);
    ui->stackedWidget->insertWidget(2, settings_page);

    //set to home page
    ui->stackedWidget->setCurrentIndex(0);

    //controls for main page management
    QObject::connect(settings_page, &SettingsWindow::go_back, this,
                     [this] {ui->stackedWidget->setCurrentIndex(0);});
    QObject::connect(info_page, &InfoWindow::go_back, this,
                     [this] {ui->stackedWidget->setCurrentIndex(0);});
}

MainWindow::~MainWindow()
{
    delete ui;
}

void MainWindow::on_info_button_clicked()
{
    // qInfo() << "IN INFO\n";
    // qInfo() << ui->stackedWidget << ", " << ui->stackedWidget->count()
    //         << ", " << ui->stackedWidget->currentIndex();
    // ui->stackedWidget->setCurrentIndex(info_page);
    ui->stackedWidget->setCurrentIndex(1);
}

void MainWindow::on_settings_button_clicked()
{
    ui->stackedWidget->setCurrentIndex(2);
}

void MainWindow::on_quit_button_clicked()
{
    this->close();
}

