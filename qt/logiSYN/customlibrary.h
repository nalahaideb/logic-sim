/**
 * @file customlibrary.h
 * @brief Custom circuits: storage, name rules, and turning them into simulator parts.
 */

#ifndef CUSTOMLIBRARY_H
#define CUSTOMLIBRARY_H

#include <QMap>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <functional>
#include <memory>
#include <string>
#include <vector>
#include "Module.h"
#include "lazyevaluator.h"
#include "component_wrapper.h"
#include "truthtable.h"

/**
 * @class CustomLibrary
 * @brief User-made circuits ("custom circuits"), built in the editor window
 *        (Sandbox.qml with @c editorMode).
 *
 * Storage: one JSON file per circuit, @c name.json in circuits_dir():
 * @verbatim
   { "format": 1, "name": "half_adder",
     "inputs":  [ { "name": "A", "net": "a" }, ... ],   ports in pin order, with their inner net
     "outputs": [ { "name": "S", "net": "n2" }, ... ],
     "netlist": { "nets": [...], "gates": [...] },        getNetlist() of the editor canvas
     "layout":  { ... } }                                  exportLayout() of the editor canvas, for re-editing
   @endverbatim
 *
 * A custom part inside a netlist is a gate entry
 * <tt>{ "type": "CUSTOM", "params": { "name": ... }, "pins": { portName: netName } }</tt>.
 * Pins are bound by port @e name, so changing the inner circuit's ports later never breaks
 * the outer one: new ports are unconnected, removed ones are dropped.
 *
 * - Simulation (submit): a combinational circuit with at most kMaxTableInputs input bits
 *   becomes one TruthTableGate, looking its outputs up in table(). Any other circuit is
 *   module() flattened by Simulator::instantiate.
 * - Preview: flatten() expands a custom part into LazyGates the same way
 *   (each output port through a @c buf, like the Module).
 */
class CustomLibrary
{
public:
    /**
     * @brief Folder holding the circuit files.
     * @return @c $LOGISYN_CIRCUITS_DIR if set. Otherwise, in a portable build
     *         (CMake option @c LOGISYN_PORTABLE, used for packaged releases), a @c circuits
     *         folder next to the @c .AppImage file (when @c $APPIMAGE is set) or next to the
     *         executable. Otherwise the folder compiled in by CMake (@c LOGISYN_CIRCUITS_DIR,
     *         default @c qt/logiSYN/circuits). It may not exist yet; save() creates it.
     */
    static QString circuits_dir();

    /**
     * @brief (Re)reads every @c *.json in circuits_dir(), replacing what was loaded before.
     *
     * Malformed files (bad JSON, or missing name / netlist / ports) are skipped with a
     * warning, so one broken file never hides the others.
     */
    void load_all();

    bool contains(const QString & name) const;
    QVariantMap get(const QString & name) const;
    QStringList names() const;

    /**
     * @brief Checks whether a circuit may be called @p name.
     *
     * Rules: starts with a letter, letters / digits / @c _ only, at most 32 characters; not a
     * reserved name (reserved_names(), or anything BuiltinGate::typeFromName accepts); not
     * the name of another circuit, ignoring case (file names must work on case-insensitive disks).
     *
     * @param name    The proposed name.
     * @param editing Name of the circuit being edited, which may keep its own name;
     *                empty for a new circuit.
     * @return An empty string if the name is fine, else a message for the user.
     */
    QString validate_name(const QString & name, const QString & editing = QString()) const;

    /**
     * @brief Validates a circuit definition and writes it to circuits_dir().
     *
     * Checks the name (validate_name()), that there is at least one input and one output,
     * that port names are unique (ignoring case, since INPUT nets are named after them),
     * and that every custom part it uses exists and does not lead back to it.
     * On success the definition replaces any previous one and cached Modules are dropped.
     *
     * @param def     The definition, in the file format described on the class.
     * @param editing Name of the circuit being edited (see validate_name()); empty for a new one.
     * @return An empty string on success, else the reason it was not saved.
     */
    QString save(const QVariantMap & def, const QString & editing = QString());

    /**
     * @brief Deletes a circuit and its file, unless another circuit uses it.
     * @return An empty string on success, else the reason (for example the circuits using it).
     */
    QString remove(const QString & name);

    /**
     * @brief Circuits that contain @p name, directly or through other circuits.
     * @return Their names; empty if nothing uses it.
     */
    QStringList dependents(const QString & name) const;

    /**
     * @brief The library as Sandbox.qml's @c setCustomLibrary expects it.
     * @return <tt>{ name: { inputs: [port names], outputs: [port names], inputWidths: [bits],
     *         outputWidths: [bits], deps: [direct custom deps], parts: { kind or circuit name: count } } }</tt>,
     *         one entry per port (pin) in pin order. @c parts feeds the hover window ("2 × half_adder, 1 × OR").
     */
    QVariantMap library_for_qml() const;

    /**
     * @brief The core Module for a circuit, with nested circuits resolved.
     *
     * Input ports are the circuit's INPUT nets; each output port @c __out_LABEL is driven by
     * a @c buf from the net its OUTPUT watches. Modules are cached until the library changes.
     *
     * @throws std::invalid_argument for an unknown circuit or part.
     * @throws std::runtime_error if a circuit contains itself.
     */
    std::shared_ptr< const Module > module(const QString & name) const;

    /**
     * @brief The circuit's truth table, built on first use (TableBuilder, kTableThreads threads)
     *        and cached until the library changes.
     *
     * @return nullptr when the circuit can't be a table, and stays expanded: it has more than
     *         kMaxTableInputs input bits, a loop, or a part on the rejected list (flip-flops,
     *         latch, register, clock), here or in a circuit nested in it, or is unknown.
     */
    std::shared_ptr< const TruthTable > table(const QString & name) const;

    /**
     * @brief Port names of a circuit, in pin order (top to bottom in the editor), one per bit:
     *        a 4-bit port @c A is <tt>A[0]</tt> (least significant) .. <tt>A[3]</tt>, a 1-bit port just @c A.
     *        These are the keys of a custom part's @c pins and the Module's port order.
     */
    QStringList input_ports(const QString & name) const;
    /// @copydoc input_ports
    QStringList output_ports(const QString & name) const;

    /**
     * @brief Expands a placed custom part into plain LazyGates for the canvas preview.
     *
     * Mirrors module(): inner nets become private, ports are replaced by the outer nets bound
     * in @c entry["pins"] (by port name), and each output port becomes a @c buf.
     *
     * @param entry  A @c CUSTOM gate entry from Sandbox.qml's getNetlist() / getGates().
     * @param prefix Unique prefix for this part; inner nets are named <tt>prefix.net</tt>.
     * @param out    Receives the gates (appended).
     * @param nets   Receives the new inner net names (appended).
     * @return False (with a warning) if the circuit or a nested one is unknown or nested too deep.
     */
    bool flatten(const QVariantMap & entry, const std::string & prefix,
                 std::vector< LazyGate > & out, std::vector< std::string > & nets) const;

    // --- helpers shared with SandboxWindow ---

    /**
     * @brief Canvas kind of a non-BuiltinGate part, lower case.
     * @return @c "dff", @c "adder", @c "clock", @c "display", ... for flip-flops, latches, clocks, complex
     *         components and the 8-segment display;
     *         an empty string for BuiltinGates, INPUT, OUTPUT and CUSTOM.
     */
    static std::string component_kind(const QString & kind);

    /**
     * @brief Copies a gate entry's @c "params" (size, width, bits, op, falling, halfPeriod) into @p s.
     *        Missing settings get the canvas defaults.
     */
    static void read_params(const QVariantMap & params, ComponentWrapper & s);

    /**
     * @brief Names a custom circuit can never take (canvas kinds and core keywords), lower case.
     *
     * Sandbox.qml keeps a copy (@c reservedNames) for its live hints; tst_integration
     * checks that the two lists match.
     */
    static const QStringList & reserved_names();

    /**
     * @brief Converts one non-custom gate entry into a LazyGate.
     * @param entry A gate entry from getNetlist() (@c type, @c inputs, @c outputs, @c params).
     * @param net   Maps each net name (for example adds a custom part's prefix).
     */
    static LazyGate lazy_gate(const QVariantMap & entry, const std::function< std::string(const QString &) > & net);

private:
    /**
     * @brief A definition's ports, one entry per bit, in pin order.
     * @param def A circuit definition (file format on the class).
     * @param key @c "inputs" or @c "outputs".
     * @return (port name as in input_ports(), inner net) pairs. A bus port's inner nets come from its
     *         @c nets list (the editor's bit nets), else <tt>net[i]</tt>.
     */
    static QList< QPair< QString, QString > > port_bits(const QVariantMap & def, const char * key);

    /// Names of the custom circuits used directly in @p def's netlist.
    QStringList direct_deps(const QVariantMap & def) const;

    /**
     * @brief module() worker.
     * @param name  The circuit to build.
     * @param stack Circuits currently being built, outermost first; finding @p name in it
     *              means the circuit contains itself.
     */
    std::shared_ptr< const Module > build_module(const QString & name, QStringList & stack) const;

    /**
     * @brief True if neither @p def nor any circuit nested in it has a part on the rejected list
     *        (parts that hold state or run on their own), and every nested circuit exists.
     * @param depth Nesting level, to stop runaway recursion.
     */
    bool tabled_parts_only(const QVariantMap & def, int depth) const;

    /**
     * @brief flatten() worker for one level of nesting.
     * @param def    The circuit being expanded.
     * @param pins   Its port bindings (port name -> net name, as the outer level calls it).
     * @param outer  Maps an outer-level net name to its final name.
     * @param prefix Prefix for this level's private nets.
     * @param out    Receives the gates (appended).
     * @param nets   Receives the private net names (appended).
     * @param depth  Nesting level, to stop runaway recursion.
     */
    bool flatten_def(const QVariantMap & def, const QVariantMap & pins,
                     const std::function< std::string(const QString &) > & outer,
                     const std::string & prefix, std::vector< LazyGate > & out,
                     std::vector< std::string > & nets, int depth) const;

    QMap< QString, QVariantMap > defs_;      //keyed by circuit name
    mutable QMap< QString, std::shared_ptr< const Module > > modules_;
    mutable QMap< QString, std::shared_ptr< const TruthTable > > tables_;   //nullptr = no table
    mutable TableBuilder builder_;
};

#endif // CUSTOMLIBRARY_H
