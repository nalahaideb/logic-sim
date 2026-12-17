/**
 * @file sandboxwindow.cpp
 * @brief SandboxWindow: QML signal handlers, preview, submit and the custom circuit editor.
 */

#include "sandboxwindow.h"
#include <QJSValue>
#include <QQmlComponent>
#include <QQmlEngine>

//===========================================================================
/*
    TODO:
    [] truth tables for custom circuits
*/
//===========================================================================

namespace
{
    /// Values from QML (function results, signal arguments) may arrive as QJSValue:
    /// unwraps them to plain QVariantList / QVariantMap; anything else is returned as is.
    QVariant unwrap(const QVariant & v)
    {
        if (v.metaType() == QMetaType::fromType< QJSValue >())
            return v.value< QJSValue >().toVariant();
        return v;
    }
}

SandboxWindow::SandboxWindow(QObject * parent) : QObject(parent)
{
}

SandboxWindow::~SandboxWindow()
{
    //the editor window is created by open_editor with C++ ownership and no parent
    delete m_editor;
}

void SandboxWindow::show_window()
{
    if (!m_window)
    {
        //initiate drawing surface
        m_engine.loadFromModule("logic_sim", "Sandbox");

        if (m_engine.rootObjects().isEmpty())
        {
            qWarning("Failed to load Sandbox.qml");
            return;
        }

        m_window = qobject_cast<QQuickWindow *>(m_engine.rootObjects().constLast());

        if (!m_window)
        {
            qWarning("Sandbox.qml root must be a Window or ApplicationWindow");
            return;
        }

        //QML -> C++ connections (signals declared at the top of Sandbox.qml)
        connect(m_window, SIGNAL(user_submit(QVariant,QVariant,QVariant,QVariant,QString)),
                this,     SLOT(submit_received(QVariant,QVariant,QVariant,QVariant,QString)));
        connect(m_window, SIGNAL(custom_circuit()), this, SLOT(custom_circuit_received()));
        connect(m_window, SIGNAL(input_toggled(QString,bool)),
                this,     SLOT(input_toggled(QString,bool)));
        connect(m_window, SIGNAL(step_requested()), this, SLOT(step_requested()));
        connect(m_window, SIGNAL(layout_changed()), this, SLOT(layout_changed_received()));
        connect(m_window, SIGNAL(edit_circuit(QString)), this, SLOT(edit_circuit_received(QString)));
        connect(m_window, SIGNAL(delete_circuit(QString)), this, SLOT(delete_circuit_received(QString)));

        //custom circuits saved on disk -> "Custom" palette section
        library_.load_all();
        push_library(m_window);
        run_preview(m_window);
    }
    //only call if minimized
    if (m_window->windowStates() & Qt::WindowMinimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}

//===========================================================================
// slots
//===========================================================================
void SandboxWindow::custom_circuit_received()
{
    open_editor(QString());
}

void SandboxWindow::edit_circuit_received(const QString & name)
{
    if (!library_.contains(name))
    {
        show_message(m_window, "No custom circuit called \"" + name + "\".");
        return;
    }
    open_editor(name);
}

void SandboxWindow::delete_circuit_received(const QString & name)
{
    const QString problem = library_.remove(name);
    if (!problem.isEmpty())
    {
        show_message(m_window, problem);
        return;
    }
    push_library(m_window);
    show_message(m_window, "Deleted \"" + name + "\".");
}

//===========================================================================
// custom circuit editor: a second Sandbox.qml window in editor mode
//===========================================================================
void SandboxWindow::open_editor(const QString & name)
{
    if (m_editor)
    {
        m_editor->raise();
        m_editor->requestActivate();
        return;
    }

    QQmlComponent component(&m_engine, "logic_sim", "Sandbox");
    QObject * obj = component.createWithInitialProperties({ { "editorMode", true }, { "editName", name } });
    m_editor = qobject_cast< QQuickWindow * >(obj);
    if (!m_editor)
    {
        qWarning() << "[SandboxWindow::open_editor]: cannot create the editor" << component.errorString();
        delete obj;
        return;
    }
    QQmlEngine::setObjectOwnership(m_editor, QQmlEngine::CppOwnership);
    editing_ = name;

    connect(m_editor, SIGNAL(editor_done(QString,QVariant,QVariant,QVariant,QVariant)),
            this,     SLOT(editor_done_received(QString,QVariant,QVariant,QVariant,QVariant)));
    connect(m_editor, SIGNAL(editor_cancel()), this, SLOT(editor_cancel_received()));
    connect(m_editor, SIGNAL(layout_changed()), this, SLOT(editor_preview()));
    connect(m_editor, SIGNAL(input_toggled(QString,bool)), this, SLOT(editor_preview()));

    push_library(m_editor);
    if (!name.isEmpty())
        QMetaObject::invokeMethod(m_editor, "importLayout",
                                  Q_ARG(QVariant, library_.get(name).value("layout")));
    run_preview(m_editor);
    m_editor->show();
    m_editor->raise();
    m_editor->requestActivate();
}

void SandboxWindow::close_editor()
{
    if (!m_editor)
        return;
    QQuickWindow * w = m_editor;
    m_editor = nullptr;
    editing_.clear();
    w->hide();
    w->deleteLater();
}

void SandboxWindow::editor_done_received(const QString & name, const QVariant & inputs,
                                         const QVariant & outputs, const QVariant & netlist,
                                         const QVariant & layout)
{
    QVariantMap def;
    def["name"] = name;
    def["inputs"] = unwrap(inputs).toList();
    def["outputs"] = unwrap(outputs).toList();
    def["netlist"] = unwrap(netlist).toMap();
    def["layout"] = unwrap(layout).toMap();

    const QString problem = library_.save(def, editing_);
    if (!problem.isEmpty())
    {
        show_message(m_editor, problem);
        return;
    }
    close_editor();

    //placed copies follow the new ports (Sandbox.qml re-points wires by port name)
    push_library(m_window);
    built_ = false;
    run_preview(m_window);
    show_message(m_window, "Saved \"" + name + "\" to " + CustomLibrary::circuits_dir());
}

void SandboxWindow::editor_cancel_received()
{
    close_editor();
}

void SandboxWindow::editor_preview()
{
    run_preview(m_editor);
}

void SandboxWindow::push_library(QQuickWindow * w)
{
    if (!w)
        return;
    QMetaObject::invokeMethod(w, "setCustomLibrary",
                              Q_ARG(QVariant, library_.library_for_qml()),
                              Q_ARG(QVariant, CustomLibrary::circuits_dir()));
}

void SandboxWindow::show_message(QQuickWindow * w, const QString & text)
{
    if (w)
        QMetaObject::invokeMethod(w, "showMessage", Q_ARG(QVariant, text));
}

void SandboxWindow::submit_received(const QVariant & nets_in, const QVariant & gates_in,
                                    const QVariant & inputs_in, const QVariant & outputs_in,
                                    const QString & mode)
{
    //QML arrays may arrive as QJSValue: unwrap once, everything below sees plain lists / maps
    const QVariant nets = unwrap(nets_in), gates = unwrap(gates_in);
    const QVariant inputs = unwrap(inputs_in), outputs = unwrap(outputs_in);

    //clear entire sim on each submit for fresh computation
    sim.clear();
    //nets first, gates, inputs and outputs look their nets up by name
    sim.add_nets(nets.toStringList());
    sim.add_gates(wrap_gates(gates));
    sim.add_components(wrap_components(gates));
    add_custom_parts(gates);
    sim.add_inputs(construct_inputs(inputs));
    sim.add_outputs(construct_outputs(outputs));

    qDebug() << "[SandboxWindow::submit_received]:" << sim.get_nets().size() << "nets,"
             << sim.get_gates().size() << "gates (incl. inputs), mode" << mode;

    mode_ = mode;
    built_ = true;

    if (mode_ == "step")
    {
        //settle at t = 0, then the user advances with "next"
        sim.initialize();
        push_state(sim.idle() ? Simulator::Result::Idle : Simulator::Result::Ok);
    }
    else
        push_state(sim.run());
}

void SandboxWindow::input_toggled(const QString & name, bool value)
{
    if (!built_)
    {
        //no submitted circuit yet, itll just compute guaranteed values on the canvas
        run_preview(m_window);
        return;
    }
    sim.set_input(name.toStdString(), value);
    if (mode_ == "step")
        //change pending, eachj press of step advances event queue buffer
        push_state(Simulator::Result::Ok);
    else
        push_state(sim.run());
}

void SandboxWindow::step_requested()
{
    if (!built_)
        return;
    push_state(sim.step());
}

void SandboxWindow::layout_changed_received()
{
    //submitted circuit no longer matches the canvas,
    //sim will fall back to lazy evaluation
    built_ = false;
    run_preview(m_window);
}

//lazy evaluator that computes guaranteed (non-oscillating) circuits / gates,
//for the sandbox or the custom circuit editor (whichever window `w` is)
void SandboxWindow::run_preview(QQuickWindow * w)
{
    if (!w)
        return;

    QVariant ret;
    if (!QMetaObject::invokeMethod(w, "getNetlist", Q_RETURN_ARG(QVariant, ret)))
    {
        qWarning("[SandboxWindow::run_preview]: Sandbox.qml has no getNetlist()");
        return;
    }
    const QVariantMap netlist = unwrap(ret).toMap();

    std::vector< std::string > nets;
    for (const auto & n : netlist["nets"].toStringList())
        nets.push_back(n.toStdString());
    const std::size_t canvas_nets = nets.size();

    std::vector< LazyGate > gates;
    int custom_index = 0;
    for (const QVariant & v : netlist["gates"].toList())
    {
        const QVariantMap m = unwrap(v).toMap();
        if (m["type"].toString() == "CUSTOM")
        {
            //expanded into its gates; inner nets get a private prefix
            const std::string prefix = m["params"].toMap()["name"].toString().toStdString()
                                       + std::to_string(custom_index++);
            library_.flatten(m, prefix, gates, nets);
            continue;
        }
        gates.push_back(CustomLibrary::lazy_gate(m, [](const QString & n) { return n.toStdString(); }));
    }

    std::vector< std::pair< std::string, bool > > inputs;
    for (const auto & in : construct_inputs(netlist["inputs"]))
        inputs.emplace_back(in.net, in.value);

    const LazyEvaluator::Values values = LazyEvaluator::evaluate(nets, gates, inputs);

    //"?" = unevaluated (depends on a flip-flop / latch / loop, or floating)
    auto to_string = [](LogicValue v) {
        if (v == LogicValue::HIGH) return QString("1");
        if (v == LogicValue::LOW)  return QString("0");
        return QString("?");
    };

    //only the canvas nets (not the nets inside custom parts)
    QVariantMap net_values;
    for (std::size_t i = 0; i < canvas_nets; ++i)
    {
        auto it = values.find(nets[i]);
        net_values.insert(QString::fromStdString(nets[i]),
                          to_string(it == values.end() ? LogicValue::UNKNOWN : it->second));
    }

    QVariantMap output_values;
    for (const auto & [label, net] : construct_outputs(netlist["outputs"]))
    {
        auto it = values.find(net);
        output_values.insert(QString::fromStdString(label),
                             to_string(it == values.end() ? LogicValue::UNKNOWN : it->second));
    }

    QMetaObject::invokeMethod(w, "applySimState",
                              Q_ARG(QVariant, net_values),
                              Q_ARG(QVariant, output_values),
                              Q_ARG(QVariant, QString()),
                              Q_ARG(QVariant, QString("preview")));
}

//===========================================================================
// returned data
//===========================================================================
void SandboxWindow::push_state(Simulator::Result result)
{
    if (!m_window)
        return;

    QString status;
    switch (result)
    {
        case Simulator::Result::Ok:          status = "running"; break;
        case Simulator::Result::Idle:        status = "idle"; break;
        case Simulator::Result::Oscillation: status = "oscillation"; break;
    }

    QMetaObject::invokeMethod(m_window, "applySimState",
                              Q_ARG(QVariant, sim.net_values()),
                              Q_ARG(QVariant, sim.output_values()),
                              Q_ARG(QVariant, QVariant::fromValue(qulonglong(sim.now()))),
                              Q_ARG(QVariant, status));
}

//===========================================================================
// QML QVariant -> wrapper structs
//===========================================================================
std::vector< Net * > SandboxWindow::resolve_nets(const QStringList & names) const
{
    std::vector< Net * > ret;
    for (const auto & n : names)
    {
        Net * net = sim.find_net(n.toStdString());
        if (!net)
        {
            qWarning() << "[SandboxWindow::resolve_nets]: unknown net" << n;
            return {};
        }
        ret.push_back(net);
    }
    return ret;
}

//called after insertion of nets so every pin name resolves
std::vector< GateWrapper > SandboxWindow::wrap_gates(const QVariant & gates) const
{
    std::vector< GateWrapper > sim_gates;
    for (const QVariant & v : gates.toList())
    {
        const QVariantMap m = v.toMap();
        const QString kind = m["type"].toString();
        if (!CustomLibrary::component_kind(kind).empty() || kind == "CUSTOM")
            continue;   //handled by wrap_components / add_custom_parts

        const std::optional< BuiltinGate::Type > type = get_type(kind);
        if (!type)
        {
            qWarning() << "[SandboxWindow::wrap_gates]: unknown gate type" << kind;
            continue;
        }

        const std::vector< Net * > ins = resolve_nets(m["inputs"].toStringList());
        const std::vector< Net * > outs = resolve_nets(m["outputs"].toStringList());
        if (ins.empty() || outs.empty())
        {
            qWarning() << "[SandboxWindow::wrap_gates]: skipping" << kind << "with unresolved pins";
            continue;
        }

        sim_gates.emplace_back(ins, outs, *type);
    }
    return sim_gates;
}

//flip-flops, latches and complex components, called after insertion of nets like wrap_gates
std::vector< ComponentWrapper > SandboxWindow::wrap_components(const QVariant & gates) const
{
    std::vector< ComponentWrapper > ret;
    for (const QVariant & v : gates.toList())
    {
        const QVariantMap m = v.toMap();
        const std::string kind = CustomLibrary::component_kind(m["type"].toString());
        if (kind.empty())
            continue;

        ComponentWrapper s;
        s.kind = kind;
        //a clock has no inputs and a display no outputs: only a pin whose net didn't resolve makes the part unusable
        const QStringList in_names = m["inputs"].toStringList(), out_names = m["outputs"].toStringList();
        s.inputs = resolve_nets(in_names);
        s.outputs = resolve_nets(out_names);
        CustomLibrary::read_params(unwrap(m["params"]).toMap(), s);
        if (s.inputs.size() != static_cast< std::size_t >(in_names.size())
                || s.outputs.size() != static_cast< std::size_t >(out_names.size())
                || (s.outputs.empty() && kind != "display"))
        {
            qWarning() << "[SandboxWindow::wrap_components]: skipping" << m["type"].toString()
                       << "with unresolved pins";
            continue;
        }
        ret.push_back(std::move(s));
    }
    return ret;
}

std::vector< InputWrapper > SandboxWindow::construct_inputs(const QVariant & inputs) const
{
    std::vector< InputWrapper > ret;
    for (const QVariant & v : inputs.toList())
    {
        const QVariantMap m = v.toMap();
        ret.push_back({ m["name"].toString().toStdString(),
                        m["net"].toString().toStdString(),
                        m["value"].toBool() });
    }
    return ret;
}

std::vector< std::pair< std::string, std::string > >
SandboxWindow::construct_outputs(const QVariant & outputs) const
{
    std::vector< std::pair< std::string, std::string > > ret;
    for (const QVariant & v : outputs.toList())
    {
        const QVariantMap m = v.toMap();
        ret.emplace_back(m["name"].toString().toStdString(),
                         m["net"].toString().toStdString());
    }
    return ret;
}

//QML kinds are upper case ("NAND"), simulators names are lower case ("nand")
std::optional< BuiltinGate::Type > SandboxWindow::get_type(const QString & kind) const
{
    return BuiltinGate::typeFromName(kind.toLower().toStdString());
}

//custom circuits: each CUSTOM entry becomes one TruthTableGate when the circuit has a table
//(combinational, at most 16 input bits), else Simulator::instantiate of its core Module.
//Ports are bound by name ("pins"), unwired ones are nullptr (unconnected).
void SandboxWindow::add_custom_parts(const QVariant & gates)
{
    int k = 0;
    for (const QVariant & v : gates.toList())
    {
        const QVariantMap m = unwrap(v).toMap();
        if (m["type"].toString() != "CUSTOM")
            continue;
        const QString name = m["params"].toMap()["name"].toString();
        const QVariantMap pins = m["pins"].toMap();
        try
        {
            std::vector< Net * > ins, outs;
            for (const QString & port : library_.input_ports(name))
                ins.push_back(sim.find_net(pins.value(port).toString().toStdString()));
            for (const QString & port : library_.output_ports(name))
                outs.push_back(sim.find_net(pins.value(port).toString().toStdString()));
            const std::string instance = name.toStdString() + std::to_string(k++);
            if (const auto table = library_.table(name))
                sim.add_table_part(table, ins, outs, instance);
            else
                sim.add_instance(*library_.module(name), ins, outs, instance);
        }
        catch (const std::exception & e)
        {
            qWarning() << "[SandboxWindow::add_custom_parts]:" << name << e.what();
        }
    }
}
