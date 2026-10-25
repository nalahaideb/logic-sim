#include "simwrapper.h"

SimWrapper::SimWrapper()
{

}

void SimWrapper::run()
{
    backend_simulator.runUntilIdle();
}

void SimWrapper::run_until(uint64_t time)
{
    backend_simulator.run(time);
}

void SimWrapper::reset()
{
    backend_simulator.reset();
}

//DOES NOT RESET SIMULATOR CLOCK
void SimWrapper::clear()
{
}

void SimWrapper::add_inputs(const std::vector< Input * > & inputs)
{
    try
    {
     //   backend_simulator.addInput();
    }
    catch (...)
    {

    }
}

void SimWrapper::add_nets(const QList< QString > & wires)
{
    try
    {
        for (const auto & s : wires)
            backend_simulator.addNet(s.toStdString());
    }
    catch (...)
    {
        qWarning() << "[SimWrapper::add_nets]: CAUGHT ERROR\n";
    }
    // const auto k = get_nets();
    // qWarning() << "\n====================BEGIN INSERTED NETS====================\n";
    // for (const auto & f : k)
    //     qWarning() << f->getName();
    // qWarning() << "\n====================END INSERTED NETS====================";
}

void SimWrapper::add_gates(const std::vector< GateWrapper > & gates)
{
    try
    {
        //maybe try to update gatewrapper ID after insertion, since sim assigns one
        //would help for modeling sim internals in wrapper classes / qt frontend
        for (const auto & g : gates)
            backend_simulator.addGate(g.get_type(), g.get_inputs(), g.get_outputs());
    }
    catch (...)
    {

    }

}

Net * SimWrapper::find_net(const std::string & name) const
{
    return backend_simulator.findNet(name);
}

// void SimWrapper::add_outputs(const std::vector< GateWrapper * > & outputs)
// {
//     try
//     {

//     }
//     catch (...)
//     {

//     }
// }

void SimWrapper::reset_simulator()
{
    backend_simulator.reset();
}

void SimWrapper::is_oscillating()
{

}

std::vector< Net * > SimWrapper::get_nets() const
{
    return backend_simulator.nets();
}
std::vector< Gate * > SimWrapper::get_gates() const
{
    return backend_simulator.gates();
}
std::vector< Input * > SimWrapper::get_inputs() const
{
    std::vector< Input * > placeholder;
    return placeholder;
}
