#ifndef SANDBOXWINDOW_H
#define SANDBOXWINDOW_H

#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QPointer>
#include <QWidget>
#include "BuiltinGate.h"
#include "simwrapper.h"

class SandboxWindow: public QObject
{
    Q_OBJECT
public:
    explicit SandboxWindow(QObject * parent = nullptr);


public slots:
    void show_window();
    void submit_received(const QVariant & nets, const QVariant & gates, const QVariant & inputs);

//signals:
    //function to send info back to QML to light up gates / wires with values or send errors

private:
    //function to pass elements from canvas into simulator
    int pass_canvas_elements();

    //function to run simulator
    int run_simulator();

    //function to clear elements from simulator
    void reset_simulator();

    //function to return inputs as simulator calculates outputs
    QVariant get_simulator_outputs();

    //have to give sim access to m_engine / m_window to retrieve gates. or maybe just pass the gate info
    //into sim when this window calls on it?
    SimWrapper sim;
    QQmlApplicationEngine m_engine;
    QPointer<QQuickWindow> m_window;
};

#endif // SANDBOXWINDOW_H
