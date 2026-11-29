/**
 * @file infowindow.h
 * @brief The Info page of the start menu.
 */

#ifndef INFOWINDOW_H
#define INFOWINDOW_H

#include <QDialog>

namespace Ui
{
    class InfoWindow;
}

/**
 * @class InfoWindow
 * @brief The Info page of the start menu. Shown inside MainWindow's stacked widget.
 */
class InfoWindow : public QDialog
{
    Q_OBJECT

public:
    explicit InfoWindow(QWidget *parent = nullptr);
    ~InfoWindow();

signals:
    /// OK pressed: MainWindow switches back to the home page.
    void go_back();

private slots:
    void on_info_ok_button_clicked();

private:
    Ui::InfoWindow * ui;
};

#endif // INFOWINDOW_H
