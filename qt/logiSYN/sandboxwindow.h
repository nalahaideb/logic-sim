#ifndef SANDBOXWINDOW_H
#define SANDBOXWINDOW_H

#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QPointer>
#include <QWidget>
#include <optional>
#include <string>
#include <utility>
#include <vector>
#include "BuiltinGate.h"
#include "simwrapper.h"

class SandboxWindow: public QObject
{
    Q_OBJECT
public:
    explicit SandboxWindow(QObject * parent = nullptr);

public slots:
    void show_window();

    void custom_circuit_received();
    //slot to receive data from Sandbox.qml
    //mode determines if it is step or instant evaluation ("instant" or "step" in qml)
    void submit_received(const QVariant & nets, const QVariant & gates,
                         const QVariant & inputs, const QVariant & outputs,
                         const QString & mode);

    //input type toggled on qml canvas
    void input_toggled(const QString & name, bool value);

    //"next" button pressed in qml to advance step counter
    void step_requested();

    //canvas layout changed
    void layout_changed_received();

private:

    //send net values, output values, sim time and status back to Sandbox.qml
    void push_state(Simulator::Result result);

    //lazy evaluation, pull netlist from Sandbox.qml,
    //compute guaranteed values, push them back
    void run_preview();

    std::optional< BuiltinGate::Type > get_type(const QString & kind) const;
    std::vector< InputWrapper > construct_inputs(const QVariant & inputs) const;
    std::vector< std::pair< std::string, std::string > > construct_outputs(const QVariant & outputs) const;
    std::vector< GateWrapper > wrap_gates(const QVariant & gates) const;
    std::vector< StorageWrapper > wrap_storage(const QVariant & gates) const;

    //net names -> Net*, empty vector is sent if any unknown values are found
    std::vector< Net * > resolve_nets(const QStringList & names) const;

    SimWrapper sim;
    QString mode_ = "instant";
    //true while the simulator matches the canvas
    bool built_ = false;

    QQmlApplicationEngine m_engine;
    QPointer< QQuickWindow > m_window;
};

#endif // SANDBOXWINDOW_H
