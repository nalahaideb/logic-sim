#include "mainwindow.h"
#include "./ui_mainwindow.h"
#include "settingswindow.h"
#include "infowindow.h"
#include "sandboxwindow.h"

// QObject::connect(sender,
//                  &Sender::eventPerformed,
//                  receiver,
//                  &Receiver::on_eventPerformed);
MainWindow::MainWindow(QWidget *parent)
    : QMainWindow(parent), ui(new Ui::MainWindow)
{
    ui->setupUi(this);

    //add ptr to pages
    settings_page = new SettingsWindow;
    info_page = new InfoWindow;
    sandbox_page = new SandboxWindow;

    //add pages for buttons
    ui->stackedWidget->insertWidget(1, info_page);
    ui->stackedWidget->insertWidget(2, settings_page);

    //set to home page
    ui->stackedWidget->setCurrentIndex(0);

    //controls for main page navigation (to - from)
    //the consensus is to use a lambda, but i think the original way is more readable.
    //not gonna make a function for it though so it stays like this for now.
    QObject::connect(settings_page, &SettingsWindow::go_back, this,
                     [this] {ui->stackedWidget->setCurrentIndex(0);});
    QObject::connect(info_page, &InfoWindow::go_back, this,
                     [this] {ui->stackedWidget->setCurrentIndex(0);});

    QObject::connect(this, &MainWindow::on_sandbox_button_clicked,
                     sandbox_page, &SandboxWindow::show_window);
}

MainWindow::~MainWindow()
{
    delete ui;
}

//main window vertical button layout func defs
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
    this->close();
}


