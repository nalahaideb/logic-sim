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
#include "customlibrary.h"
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

    //custom circuits: Custom palette section (right-click a tile) -> edit / delete
    void edit_circuit_received(const QString & name);
    void delete_circuit_received(const QString & name);

    //editor window (Sandbox.qml, editorMode): Done / Cancel / any change (live preview)
    void editor_done_received(const QString & name, const QVariant & inputs, const QVariant & outputs,
                              const QVariant & netlist, const QVariant & layout);
    void editor_cancel_received();
    void editor_preview();

private:

    //send net values, output values, sim time and status back to Sandbox.qml
    void push_state(Simulator::Result result);

    //lazy evaluation, pull netlist from a Sandbox.qml window (sandbox or editor),
    //compute guaranteed values, push them back
    void run_preview(QQuickWindow * w);

    //custom circuit editor: second Sandbox.qml window in editor mode ("" = new circuit)
    void open_editor(const QString & name);
    void close_editor();
    //library -> Sandbox.qml (setCustomLibrary), notices (showMessage)
    void push_library(QQuickWindow * w);
    void show_message(QQuickWindow * w, const QString & text);
    //CUSTOM entries of a submitted netlist -> Simulator::instantiate
    void add_custom_parts(const QVariant & gates);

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
    QPointer< QQuickWindow > m_editor;
    QString editing_;           //name of the circuit open in the editor ("" = new)
    CustomLibrary library_;
};

#endif // SANDBOXWINDOW_H
