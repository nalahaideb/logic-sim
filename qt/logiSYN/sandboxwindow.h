/**
 * @file sandboxwindow.h
 * @brief C++ side of the Sandbox window: QML signals in, simulator / preview results out.
 */

#ifndef SANDBOXWINDOW_H
#define SANDBOXWINDOW_H

#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QPointer>
#include <optional>
#include <string>
#include <utility>
#include <vector>
#include "BuiltinGate.h"
#include "customlibrary.h"
#include "simwrapper.h"

/**
 * @class SandboxWindow
 * @brief Owns the Sandbox window (Sandbox.qml), the custom circuit editor window, the
 *        simulator and the custom circuit library.
 *
 * The QML side holds the canvas; this class answers its signals:
 * - @c layout_changed / @c input_toggled -> run_preview(): guaranteed values via LazyEvaluator.
 * - @c user_submit -> submit_received(): builds the real simulator (SimWrapper) and runs it.
 * - @c step_requested -> step_requested(): one simulator step in step mode.
 * - @c custom_circuit / @c edit_circuit / @c delete_circuit -> the custom circuit editor.
 *
 * Results go back through the QML functions @c applySimState, @c setCustomLibrary,
 * @c showMessage and @c importLayout (see tst_integration's contract test).
 */
class SandboxWindow: public QObject
{
    Q_OBJECT
public:
    explicit SandboxWindow(QObject * parent = nullptr);
    /// Closes the custom circuit editor if open; the engine member destroys the Sandbox window.
    ~SandboxWindow() override;

public slots:
    /**
     * @brief Shows the Sandbox window, creating it (and loading the custom circuit library)
     *        on first use.
     */
    void show_window();

    /// Toolbar "custom circuit" / Custom section "+ new": opens the editor for a new circuit.
    void custom_circuit_received();

    /**
     * @brief Builds the circuit on the canvas in a fresh simulator and runs it.
     *
     * The arguments are the parts of Sandbox.qml's getNetlist() (they may arrive as QJSValue).
     * The submitted simulation stays in use (built_) until the layout changes.
     *
     * @param nets    Net names.
     * @param gates   Gate entries: BuiltinGates, components (with @c params), custom parts (with @c pins).
     * @param inputs  INPUT items: name, net, value.
     * @param outputs OUTPUT items: name, net.
     * @param mode    @c "instant" (run until idle) or @c "step" (settle at t = 0, then step()).
     */
    void submit_received(const QVariant & nets, const QVariant & gates,
                         const QVariant & inputs, const QVariant & outputs,
                         const QString & mode);

    /**
     * @brief An INPUT was toggled: drives the submitted simulation if there is one
     *        (applied on the next step in step mode), otherwise refreshes the preview.
     */
    void input_toggled(const QString & name, bool value);

    /// "next" in step mode: advances the submitted simulation by one step.
    void step_requested();

    /// The canvas changed: the submitted simulation no longer matches, so back to the preview.
    void layout_changed_received();

    /// Custom section, right-click a tile -> Edit...: reopens that circuit in the editor.
    void edit_circuit_received(const QString & name);
    /**
     * @brief Custom section, right-click a tile -> Delete...: deletes the circuit unless another
     *        circuit uses it (QML has already checked that no copy is placed).
     */
    void delete_circuit_received(const QString & name);

    /**
     * @brief Editor Done: saves the circuit (CustomLibrary::save), closes the editor and updates
     *        the sandbox. If saving fails, the editor stays open and shows the reason.
     * @param name    The circuit name from the editor's name field.
     * @param inputs  Input ports in pin order, <tt>[{ name, net }]</tt>.
     * @param outputs Output ports in pin order, likewise.
     * @param netlist The editor's getNetlist().
     * @param layout  The editor's exportLayout(), kept for re-editing.
     */
    void editor_done_received(const QString & name, const QVariant & inputs, const QVariant & outputs,
                              const QVariant & netlist, const QVariant & layout);
    /// Editor Cancel (or window closed, after the user confirmed): closes the editor unsaved.
    void editor_cancel_received();
    /// Any change in the editor: refreshes the editor's own live preview.
    void editor_preview();

private:

    /// Sends the submitted simulation's net values, OUTPUT values, time and status to the sandbox.
    void push_state(Simulator::Result result);

    /**
     * @brief Live preview for one window (the sandbox or the editor): pulls its netlist,
     *        expands custom parts, computes the guaranteed values (LazyEvaluator) and sends them
     *        back with status @c "preview". Values that can't be guaranteed are @c "?".
     */
    void run_preview(QQuickWindow * w);

    /**
     * @brief Opens the custom circuit editor: a second Sandbox.qml window with @c editorMode,
     *        modal over the sandbox. Raises it instead if it is already open.
     * @param name Circuit to edit (its saved layout is loaded); empty for a new circuit.
     */
    void open_editor(const QString & name);
    /// Hides and deletes the editor window.
    void close_editor();
    /// Sends the library and the circuits folder to a window's @c setCustomLibrary.
    void push_library(QQuickWindow * w);
    /// Shows a timed notice in a window (its @c showMessage); does nothing if @p w is null.
    void show_message(QQuickWindow * w, const QString & text);
    /**
     * @brief Adds each @c CUSTOM gate entry of a submitted netlist to the simulator: one
     *        TruthTableGate when the circuit has a CustomLibrary::table(), else Simulator::instantiate
     *        of its core Module. Ports are bound by name; unwired ports are unconnected. Errors are
     *        logged and that part is skipped.
     */
    void add_custom_parts(const QVariant & gates);

    /// Canvas kind (upper case, "NAND") -> BuiltinGate type; nullopt if it isn't a BuiltinGate.
    std::optional< BuiltinGate::Type > get_type(const QString & kind) const;
    std::vector< InputWrapper > construct_inputs(const QVariant & inputs) const;
    /// OUTPUT entries -> (label, net name) pairs.
    std::vector< std::pair< std::string, std::string > > construct_outputs(const QVariant & outputs) const;
    /// BuiltinGate entries -> GateWrappers (other kinds are skipped). Call after the nets exist.
    std::vector< GateWrapper > wrap_gates(const QVariant & gates) const;
    /// Flip-flop / latch / clock / complex entries -> ComponentWrappers. Call after the nets exist.
    std::vector< ComponentWrapper > wrap_components(const QVariant & gates) const;

    /**
     * @brief Net names -> the simulator's nets.
     * @return One pointer per name, or an empty vector if any name is unknown.
     */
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
