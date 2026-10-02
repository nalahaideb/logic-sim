#include "mainwindow.h"
#include "./ui_mainwindow.h"

MainWindow::MainWindow(QWidget *parent)
    : QMainWindow(parent)
    , ui(new Ui::MainWindow)
{
    ui->setupUi(this);
    //stackedWidget->setCurrentIndex(0);

}

MainWindow::~MainWindow()
{
    delete ui;
}

void MainWindow::on_info_button_clicked()
{

}

void MainWindow::on_settings_button_clicked()
{

}


void MainWindow::on_quit_button_clicked()
{
    this->close();
}

