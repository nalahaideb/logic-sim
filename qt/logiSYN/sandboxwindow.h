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

    //slot to receive data from Sandbox.qml
    void submit_received(const QVariant & nets, const QVariant & gates, const QVariant & inputs);

signals:
    void event_queue_output_ready();

private:
    //run simulator
    int run_simulator();

    //clear elements from simulator
    void reset_simulator();

    //todo: need two modes of output, "step" and "instant eval"
    //return inputs as simulator calculates outputs
    QVariant get_simulator_outputs();
    QVariant get_sim_output_at_time(const uint64_t time);

    SimWrapper sim;
    QQmlApplicationEngine m_engine;
    QPointer< QQuickWindow > m_window;
    BuiltinGate::Type get_type(const std::string s);
    std::vector< GateWrapper > wrap_gates(const QVariant & gates);
};

#endif // SANDBOXWINDOW_H
