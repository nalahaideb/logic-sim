#include "sandboxwindow.h"
#include "gatewrapper.h"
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

        //set up connection for submit button in QML canvas
        QObject::connect(m_window, SIGNAL(user_submit(QVariant, QVariant, QVariant)),
                          this, SLOT(submit_received(QVariant, QVariant, QVariant)));
    }
    //only call if minimized
    if (m_window->windowStates() & Qt::WindowMinimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}

//debug for now, correctly receives gate/net/input info
void SandboxWindow::submit_received(const QVariant & nets, const QVariant & gates, const QVariant & inputs)
{
    //qWarning() << "nets:" << nets.toStringList();

    //call to sim to insert net objects
    sim.add_nets(nets.toStringList());

    //wrap gates for insertion into sim
    sim.add_gates(wrap_gates(gates));

    // for (const QVariant &v : inputs.toList())
    // {
    //     QVariantMap m = v.toMap();
    //     qWarning() << "input" << m["name"].toString() << "net" << m["net"].toString()
    //                << "value" << m["value"].toBool();
    // }
}

//called after insertion of nets to avoid gates that lack all inputs
//todo: prevent gates without defined inputs to be sent to sim,
//      it doesnt actually get evaluated by the sim but its more
//      clear that they are not to be evaluated, since no inputs
//      exist that let them compute an output
std::vector< GateWrapper > SandboxWindow::wrap_gates(const QVariant & gates)
{
    std::vector< GateWrapper > sim_gates;
    for (const QVariant &v : gates.toList())
    {
        QVariantMap m = v.toMap();
        // qWarning() << "gate" << m["type"].toString()
        //            << "in" << m["inputs"].toStringList()
        //            << "out" << m["outputs"].toStringList()
        //            << "name" << m["name"];
        std::vector< Net * > gate_input;
        //move this to function later
        //add input wires to vector
        for (const auto & wire : m["inputs"].toStringList())
        {
            qWarning() << "wirestr = " << wire.toStdString();
            //wire must already be in sim in order for gate to be added
            Net * sim_wire = sim.find_net(wire.toStdString());
            //qWarning() << "sim_wire value = " << sim_wire;
            if (sim_wire == NULL)
            {
                gate_input.clear();
                qWarning() << "BREAKING\n";
                break;
            }
            gate_input.push_back(sim_wire);
        }

        //add output wires to vector
        std::vector< Net * > gate_output = {};

        //qvariant -> qstring -> std::string
        BuiltinGate::Type type_ = get_type(m["type"].toString().toStdString());

        //add wrapped gate to return vector if inputs are defined for it
        if (!gate_input.empty())
        {
            GateWrapper gate_(gate_input, gate_output, type_);
            sim_gates.push_back(gate_);
            qWarning() << "gate inputs:";
            for (const auto & k : gate_.get_inputs())
                qWarning() << k->getName();
        }
    }

//    qWarning() << "[SandboxWindow::wrap_gates]: gate vector size = " << sim_gates.size();
    return sim_gates;
}

//function to run simulator
int SandboxWindow::run_simulator()
{
    sim.run();
}

//function to clear elements from simulator
void SandboxWindow::reset_simulator()
{
    sim.reset();
}

//function to return inputs as simulator calculates outputs
QVariant SandboxWindow::get_simulator_outputs()
{

}

BuiltinGate::Type SandboxWindow::get_type(const std::string s)
{
    if (s == "AND")
        return BuiltinGate::Type::AND;
    else if (s == "OR")
        return BuiltinGate::Type::OR;
    else if (s == "XOR")
        return BuiltinGate::Type::XOR;
    else if (s == "NAND")
        return BuiltinGate::Type::NAND;
    else if (s == "NOT")
        return BuiltinGate::Type::NOT;
    else
        throw -1;
}
