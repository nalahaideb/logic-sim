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
#include "storage_wrapper.h"

/*
    User-made circuits ("custom circuits"), built in the editor window (Sandbox.qml, editorMode).

    Storage: one JSON file per circuit, <circuits_dir()>/<name>.json:
        { "format": 1, "name": "half_adder",
          "inputs":  [ { "name": "A", "net": "a" }, ... ],     ports in pin order, with their inner net
          "outputs": [ { "name": "S", "net": "n2" }, ... ],
          "netlist": { "nets": [...], "gates": [...] },          getNetlist() of the editor canvas
          "layout":  { ... } }                                    exportLayout() of the editor canvas, for re-editing

    A custom part inside a netlist is a gate entry { "type": "CUSTOM", "params": { "name": ... },
    "pins": { portName: netName } }: pins are bound by port NAME, so changing the inner circuit's
    ports later never breaks the outer one (new ports are unconnected, removed ones are dropped).

    Simulation (submit): module() turns a circuit into a core Module, Simulator::instantiate flattens it.
    Preview: flatten() expands a custom part into LazyGates the same way (output ports via a buf).
*/
class CustomLibrary
{
public:
    //$LOGISYN_CIRCUITS_DIR, else the compiled-in project folder (qt/logiSYN/circuits)
    static QString circuits_dir();

    //(re)reads every *.json in circuits_dir(); bad files are skipped with a warning
    void load_all();

    bool contains(const QString & name) const;
    QVariantMap get(const QString & name) const;
    QStringList names() const;

    //"" if `name` can be used for a new circuit (editing = name of the circuit being edited, may keep its name)
    QString validate_name(const QString & name, const QString & editing = QString()) const;

    //checks name, ports, dependencies (missing / cyclic), writes the file; "" on success, else the reason
    QString save(const QVariantMap & def, const QString & editing = QString());

    //deletes the file unless another circuit uses it; "" on success, else the reason
    QString remove(const QString & name);

    //circuits whose netlist contains a CUSTOM part named `name` (directly or through others)
    QStringList dependents(const QString & name) const;

    //for Sandbox.qml: { name: { inputs: [port names], outputs: [port names], deps: [direct custom deps] } }
    QVariantMap library_for_qml() const;

    //core Module for a circuit (cached, nested circuits resolved). Throws std::exception on errors.
    std::shared_ptr< const Module > module(const QString & name) const;

    //port names of a circuit, in pin order
    QStringList input_ports(const QString & name) const;
    QStringList output_ports(const QString & name) const;

    //expands a CUSTOM gate entry (from getNetlist / getGates) into plain LazyGates for the preview.
    //Inner nets are named "<prefix>.<net>" and appended to `nets`. Returns false (with a warning) on errors.
    bool flatten(const QVariantMap & entry, const std::string & prefix,
                 std::vector< LazyGate > & out, std::vector< std::string > & nets) const;

    //helpers shared with SandboxWindow
    //canvas kinds that are not BuiltinGates -> lower-case component kind, "" otherwise
    static std::string component_kind(const QString & kind);
    //"params" of a gate entry -> wrapper settings
    static void read_params(const QVariantMap & params, StorageWrapper & s);
    //one non-custom gate entry -> LazyGate (net names passed through `net`)
    static LazyGate lazy_gate(const QVariantMap & entry, const std::function< std::string(const QString &) > & net);

private:
    QStringList direct_deps(const QVariantMap & def) const;
    std::shared_ptr< const Module > build_module(const QString & name, QStringList & stack) const;
    bool flatten_def(const QVariantMap & def, const QVariantMap & pins,
                     const std::function< std::string(const QString &) > & outer,
                     const std::string & prefix, std::vector< LazyGate > & out,
                     std::vector< std::string > & nets, int depth) const;

    QMap< QString, QVariantMap > defs_;      //keyed by circuit name
    mutable QMap< QString, std::shared_ptr< const Module > > modules_;
};

#endif // CUSTOMLIBRARY_H
