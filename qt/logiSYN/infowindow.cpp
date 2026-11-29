/**
 * @file infowindow.cpp
 * @brief InfoWindow: the Info page.
 */

#include "infowindow.h"
#include "ui_infowindow.h"
#include <QDebug>

InfoWindow::InfoWindow(QWidget *parent)
    : QDialog(parent)
    , ui(new Ui::InfoWindow)
{
    ui->setupUi(this);
}

InfoWindow::~InfoWindow()
{
    delete ui;
}

void InfoWindow::on_info_ok_button_clicked()
{
    emit go_back();
}

