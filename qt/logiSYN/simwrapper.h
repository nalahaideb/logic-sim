#ifndef SIMWRAPPER_H
#define SIMWRAPPER_H

#include <QObject>
#include <QVariantMap>
#include <memory>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>
#include "Simulator.h"
#include "gatewrapper.h"
#include "input_wrapper.h"
#include "storage_wrapper.h"

//owns one Simulator built from the QML netlist; rebuilt from scratch on every submit
class SimWrapper
{
public:
    SimWrapper();

    //building (call clear() first, then nets -> gates -> inputs -> outputs)
    void add_nets(const QList< QString > & wires);
    void add_gates(const std::vector< GateWrapper > & gates);
    //flip-flops, latches and complex components (adder, mux, shifter, register), see storage_wrapper.h
    void add_storage(const std::vector< StorageWrapper > & elements);
    void add_inputs(const std::vector< InputWrapper > & inputs);
    //custom circuit: flattens `module` into the simulator (ports in order, nullptr = unconnected)
    void add_instance(const Module & module, const std::vector< Net * > & inputs,
                      const std::vector< Net * > & outputs, const std::string & name);
    //(label, net name) pairs; OUTPUT items are probes on a net, not simulator gates
    void add_outputs(const std::vector< std::pair< std::string, std::string > > & outputs);

    //throws away the whole circuit and starts a fresh simulator at time 0
    void clear();
    //back to time 0, keeps the circuit and input values
    void reset();

    //running
    void set_input(const std::string & name, bool value);
    Simulator::Result run();
    Simulator::Result step();
    void initialize();
    uint64_t now() const;
    bool idle() const;
    bool is_oscillating() const;

    //reading results: name -> "0" / "1" / "X" / "Z"
    QVariantMap net_values() const;
    QVariantMap output_values() const;

    //nullptr if no net with that name
    Net * find_net(const std::string & name) const;

    std::vector< Net * > get_nets() const;
    std::vector< Gate * > get_gates() const;

private:
    std::unique_ptr< Simulator > sim_;

    std::unordered_map< std::string, Net * > nets_;
    std::unordered_map< std::string, Input * > inputs_;
    std::unordered_map< std::string, Gate * > gates_;
    std::unordered_map< std::string, Net * > outputs_;
};

#endif // SIMWRAPPER_H
