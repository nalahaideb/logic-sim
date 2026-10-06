#ifndef INFOWINDOW_H
#define INFOWINDOW_H

#include <QDialog>

namespace Ui
{
    class InfoWindow;
}

class InfoWindow : public QDialog
{
    Q_OBJECT

public:
    explicit InfoWindow(QWidget *parent = nullptr);
    ~InfoWindow();

signals:
    void go_back();

private slots:
    void on_info_ok_button_clicked();

private:
    Ui::InfoWindow * ui;
};

#endif // INFOWINDOW_H
