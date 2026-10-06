#ifndef SANDBOXWINDOW_H
#define SANDBOXWINDOW_H

#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QPointer>
#include <QWidget>

class SandboxWindow: public QWidget
{
    Q_OBJECT
public:
    explicit SandboxWindow(QObject *parent = nullptr);

public slots:
    //void on_sandbox_open_request();
    void show_window();

signals:
    // Example of QML -> C++ communication
    void textSubmitted(const QString &text);

private:
    QQmlApplicationEngine m_engine;
    QPointer<QQuickWindow> m_window;
};

#endif // SANDBOXWINDOW_H
