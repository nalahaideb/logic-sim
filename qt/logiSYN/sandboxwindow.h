#ifndef SANDBOXWINDOW_H
#define SANDBOXWINDOW_H

#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QPointer>
#include <QWidget>

class SandboxWindow: public QObject
{
    Q_OBJECT
public:
    explicit SandboxWindow(QObject * parent = nullptr);

public slots:
    void show_window();

signals:
    void textSubmitted(const QString &text);

private:
    QQmlApplicationEngine m_engine;
    QPointer<QQuickWindow> m_window;
};

#endif // SANDBOXWINDOW_H
