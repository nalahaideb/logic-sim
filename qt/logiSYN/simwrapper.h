#ifndef SIMWRAPPER_H
#define SIMWRAPPER_H

#include <QObject>
#include "Simulator.h"
#include "gatewrapper.h"
#include <unordered_map>
class SimWrapper
{
public:
    SimWrapper();

    void add_gates(const std::vector< GateWrapper > & gates);
    void add_nets(const QList< QString > & wires);
    void add_inputs(const std::vector< Input * > & inputs);
    // void add_outputs(const std::vector<  > & inputs);
    void reset_simulator();
    void is_oscillating();
    void run();
    void reset();
    void clear();
    void run_until(uint64_t time);

    std::vector< Net * > get_nets() const;
    std::vector< Gate * > get_gates() const;
    std::vector< Input * > get_inputs() const;

    Net * find_net(const std::string & name) const;
    Net * find_gate(const std::string & name) const;
//    std::vector< Output * > get_outputs();
private:
    Simulator backend_simulator;
    //needs clock from simulator to sync gate / wire updates on canvas

    // std::unordered_map<> nets;
    // std::unordered_map<> gates;
    // std::unordered_map<> inputs;
    // std::unordered_map<> inputs;
};

#endif // SIMWRAPPER_H
