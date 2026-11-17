#include "sandboxwindow.h"
#include "gatewrapper.h"
#include "lazyevaluator.h"
#include <QJSValue>


//===========================================================================
/*
    TODO:
    [] add custom circuit init function, add a method of storing them / computing truth tables
*/
//===========================================================================

namespace
{
    //values returned from QML functions arrive as QJSValue,
    //unwrap to plain QVariantList / QVariantMap
    QVariant unwrap(const QVariant & v)
    {
        if (v.metaType() == QMetaType::fromType< QJSValue >())
            return v.value< QJSValue >().toVariant();
        return v;
    }

    //canvas kinds that are flip-flops / latches -> lower-case storage kind, "" otherwise
    std::string storage_kind(const QString & kind)
    {
        if (kind == "DFF")
            return "dff";
        if (kind == "LATCH")
            return "latch";
        return "";
    }
}

SandboxWindow::SandboxWindow(QObject * parent) : QObject(parent)
{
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
        run_preview();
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
    qDebug() << "test button circuit received";
}

void SandboxWindow::submit_received(const QVariant & nets, const QVariant & gates,
                                    const QVariant & inputs, const QVariant & outputs,
                                    const QString & mode)
{
    //clear entire sim on each submit for fresh computation
    sim.clear();
    //nets first, gates, inputs and outputs look their nets up by name
    sim.add_nets(nets.toStringList());
    sim.add_gates(wrap_gates(gates));
    sim.add_storage(wrap_storage(gates));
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
        run_preview();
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
    run_preview();
}

//lazy evaluator that computes guaranteed (non-oscillating) circuits / gates
void SandboxWindow::run_preview()
{
    if (!m_window)
        return;

    QVariant ret;
    if (!QMetaObject::invokeMethod(m_window, "getNetlist", Q_RETURN_ARG(QVariant, ret)))
    {
        qWarning("[SandboxWindow::run_preview]: Sandbox.qml has no getNetlist()");
        return;
    }
    const QVariantMap netlist = unwrap(ret).toMap();

    std::vector< std::string > nets;
    for (const auto & n : netlist["nets"].toStringList())
        nets.push_back(n.toStdString());

    std::vector< LazyGate > gates;
    for (const QVariant & v : netlist["gates"].toList())
    {
        const QVariantMap m = v.toMap();
        const QString kind = m["type"].toString();
        LazyGate g;
        const std::string storage = storage_kind(kind);
        g.kind = storage.empty() ? kind.toLower().toStdString() : storage;
        for (const auto & n : m["inputs"].toStringList())
            g.inputs.push_back(n.toStdString());
        for (const auto & n : m["outputs"].toStringList())
            g.outputs.push_back(n.toStdString());
        gates.push_back(std::move(g));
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

    QVariantMap net_values;
    for (const auto & [name, v] : values)
        net_values.insert(QString::fromStdString(name), to_string(v));

    QVariantMap output_values;
    for (const auto & [label, net] : construct_outputs(netlist["outputs"]))
    {
        auto it = values.find(net);
        output_values.insert(QString::fromStdString(label),
                             to_string(it == values.end() ? LogicValue::UNKNOWN : it->second));
    }

    QMetaObject::invokeMethod(m_window, "applySimState",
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
        if (!storage_kind(kind).empty())
            continue;   //handled by wrap_storage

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

//flip-flops / latches, called after insertion of nets like wrap_gates
std::vector< StorageWrapper > SandboxWindow::wrap_storage(const QVariant & gates) const
{
    std::vector< StorageWrapper > ret;
    for (const QVariant & v : gates.toList())
    {
        const QVariantMap m = v.toMap();
        const std::string kind = storage_kind(m["type"].toString());
        if (kind.empty())
            continue;

        StorageWrapper s{ kind,
                          resolve_nets(m["inputs"].toStringList()),
                          resolve_nets(m["outputs"].toStringList()) };
        if (s.inputs.empty() || s.outputs.empty())
        {
            qWarning() << "[SandboxWindow::wrap_storage]: skipping" << m["type"].toString()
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
