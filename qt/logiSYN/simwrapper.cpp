#include "simwrapper.h"
#include <QDebug>

namespace
{
    QString to_qstring(LogicValue v)
    {
        //qstring for LogicValue values, '0', '1', 'X', 'Z'
        return QString(QChar(static_cast< char >(v)));
    }
}

SimWrapper::SimWrapper() : sim_(std::make_unique< Simulator >())
{
}

//===========================================================================
// building
//===========================================================================
void SimWrapper::clear()
{
    //clear all maps when computing any canvas layout
    nets_.clear();
    inputs_.clear();
    gates_.clear();
    outputs_.clear();
    sim_ = std::make_unique< Simulator >();
}

void SimWrapper::reset()
{
    sim_->reset();
}

void SimWrapper::add_nets(const QList< QString > & wires)
{
    try
    {
        for (const auto & s : wires)
        {
            const std::string name = s.toStdString();
            Net & net = sim_->addNet(name);
            nets_[name] = &net;
        }
    }
    catch (const std::exception & e)
    {
        qWarning() << "[SimWrapper::add_nets]:" << e.what();
    }
}

void SimWrapper::add_gates(const std::vector< GateWrapper > & gates)
{
    //will skip gates that are not fully constructed in qml canvas
    for (const auto & g : gates)
    {
        try
        {
            BuiltinGate & gate = sim_->addGate(g.get_type(), g.get_inputs(),
                                               g.get_outputs(), g.get_name());
            gates_[gate.getName()] = &gate;
        }
        catch (const std::exception & e)
        {
            qWarning() << "[SimWrapper::add_gates]:" << g.get_type_str() << e.what();
        }
    }
}

void SimWrapper::add_storage(const std::vector< StorageWrapper > & elements)
{
    for (const auto & s : elements)
    {
        try
        {
            Gate * gate = nullptr;
            const FlipFlop::Edge ff_edge = s.falling ? FlipFlop::Edge::Falling : FlipFlop::Edge::Rising;
            if (s.kind == "dff")
                gate = &sim_->addFlipFlop(FlipFlop::Type::D, s.inputs, s.outputs, "", ff_edge);
            else if (s.kind == "tff")
                gate = &sim_->addFlipFlop(FlipFlop::Type::T, s.inputs, s.outputs, "", ff_edge);
            else if (s.kind == "jkff")
                gate = &sim_->addFlipFlop(FlipFlop::Type::JK, s.inputs, s.outputs, "", ff_edge);
            else if (s.kind == "srff")
                gate = &sim_->addFlipFlop(FlipFlop::Type::SR, s.inputs, s.outputs, "", ff_edge);
            else if (s.kind == "latch")
                gate = &sim_->addLatch(s.inputs, s.outputs);
            else if (s.kind == "adder")
                gate = &sim_->addAdder(s.inputs, s.outputs, s.size);
            else if (s.kind == "mux")
                gate = &sim_->addMux(s.inputs, s.outputs, s.width, s.bit_width);
            else if (s.kind == "shifter")
            {
                Shifter::Type t = Shifter::Type::SLL;
                if (s.op == "srl")      t = Shifter::Type::SRL;
                else if (s.op == "sra") t = Shifter::Type::SRA;
                else if (s.op == "rol") t = Shifter::Type::ROL;
                else if (s.op == "ror") t = Shifter::Type::ROR;
                gate = &sim_->addShifter(t, s.inputs, s.outputs, s.size);
            }
            else if (s.kind == "register")
                gate = &sim_->addRegister(s.inputs, s.outputs, s.size, "",
                                          s.falling ? Register::Edge::Falling : Register::Edge::Rising);
            else
            {
                qWarning() << "[SimWrapper::add_storage]: unknown kind" << s.kind;
                continue;
            }
            gates_[gate->getName()] = gate;
        }
        catch (const std::exception & e)
        {
            qWarning() << "[SimWrapper::add_storage]:" << s.kind << e.what();
        }
    }
}

void SimWrapper::add_inputs(const std::vector< InputWrapper > & inputs)
{
    for (const auto & i : inputs)
    {
        try
        {
            Net * net = find_net(i.net);
            if (!net)
            {
                qWarning() << "[SimWrapper::add_inputs]: no net" << i.net << "for input" << i.name;
                continue;
            }

            //simulator owns it, collect ptrs for setInput later
            Input & in = sim_->addInput(net, i.name,
                                        i.value ? LogicValue::HIGH : LogicValue::LOW);
            inputs_[i.name] = &in;
        }
        catch (const std::exception & e)
        {
            qWarning() << "[SimWrapper::add_inputs]:" << e.what();
        }
    }
}

void SimWrapper::add_instance(const Module & module, const std::vector< Net * > & inputs,
                              const std::vector< Net * > & outputs, const std::string & name)
{
    try
    {
        sim_->instantiate(module, inputs, outputs, name);
    }
    catch (const std::exception & e)
    {
        qWarning() << "[SimWrapper::add_instance]:" << QString::fromStdString(name) << e.what();
    }
}

void SimWrapper::add_outputs(const std::vector< std::pair< std::string, std::string > > & outputs)
{
    for (const auto & [label, net_name] : outputs)
    {
        Net * net = find_net(net_name);
        if (!net)
        {
            qWarning() << "[SimWrapper::add_outputs]: no net" << net_name << "for output" << label;
            continue;
        }
        outputs_[label] = net;
    }
}

//===========================================================================
// running
//===========================================================================
void SimWrapper::set_input(const std::string & name, bool value)
{
    auto it = inputs_.find(name);
    if (it == inputs_.end())
    {
        qWarning() << "[SimWrapper::set_input]: no input" << name;
        return;
    }
    sim_->setInput(*it->second, value ? LogicValue::HIGH : LogicValue::LOW);
}

Simulator::Result SimWrapper::run()
{
    return sim_->runUntilIdle();
}

Simulator::Result SimWrapper::step()
{
    return sim_->step();
}

void SimWrapper::initialize()
{
    sim_->initialize();
}

uint64_t SimWrapper::now() const
{
    return sim_->now();
}

bool SimWrapper::idle() const
{
    return sim_->idle();
}

bool SimWrapper::is_oscillating() const
{
    return sim_->oscillationDetected();
}

//===========================================================================
// results
//===========================================================================
QVariantMap SimWrapper::net_values() const
{
    QVariantMap m;
    for (const auto & [name, net] : nets_)
        m.insert(QString::fromStdString(name), to_qstring(net->getValue()));
    return m;
}

QVariantMap SimWrapper::output_values() const
{
    QVariantMap m;
    for (const auto & [label, net] : outputs_)
        m.insert(QString::fromStdString(label), to_qstring(net->getValue()));
    return m;
}

Net * SimWrapper::find_net(const std::string & name) const
{
    auto it = nets_.find(name);
    return it == nets_.end() ? nullptr : it->second;
}

std::vector< Net * > SimWrapper::get_nets() const
{
    return sim_->nets();
}

std::vector< Gate * > SimWrapper::get_gates() const
{
    return sim_->gates();
}
