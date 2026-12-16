/**
 * @file simwrapper.h
 * @brief The event simulator behind the Sandbox, built from the canvas netlist.
 */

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
#include "component_wrapper.h"
#include "truthtable.h"

/**
 * @class SimWrapper
 * @brief Owns one Simulator built from the QML netlist; rebuilt from scratch on every submit.
 *
 * Build order: clear(), then add_nets(), then the parts (add_gates(), add_components(),
 * add_instance()), then add_inputs() and add_outputs(). Parts and probes look their nets up
 * by name, so the nets must exist first. Every add_* skips (and logs) entries the core rejects
 * instead of aborting the whole build.
 */
class SimWrapper
{
public:
    SimWrapper();

    /// Creates one simulator net per name; a name the core rejects only loses that net.
    void add_nets(const QList< QString > & wires);
    void add_gates(const std::vector< GateWrapper > & gates);
    /// Flip-flops, latches, clocks and complex components (adder, mux, shifter, register); see component_wrapper.h.
    void add_components(const std::vector< ComponentWrapper > & elements);
    /// One Input stimulus per INPUT item, driving its net; set_input() finds them by name.
    void add_inputs(const std::vector< InputWrapper > & inputs);
    /**
     * @brief Adds a custom circuit (Simulator::instantiate of its Module).
     * @param module  The circuit (CustomLibrary::module()).
     * @param inputs  One net per input port, in the Module's port order; nullptr = unconnected.
     * @param outputs One net per output port, likewise.
     * @param name    Instance name; prefixes every gate and net it creates.
     */
    void add_instance(const Module & module, const std::vector< Net * > & inputs,
                      const std::vector< Net * > & outputs, const std::string & name);
    /**
     * @brief Adds a custom circuit as one TruthTableGate.
     * @param table   The circuit's table (CustomLibrary::table()), shared with its other copies.
     * @param inputs  One net per input port, in the Module's port order; nullptr = unconnected.
     * @param outputs One net per output port, likewise.
     * @param name    Gate name.
     */
    void add_table_part(std::shared_ptr< const TruthTable > table, const std::vector< Net * > & inputs,
                        const std::vector< Net * > & outputs, const std::string & name);
    /**
     * @brief Registers OUTPUT items as (label, net name) pairs. They are probes on a net,
     *        read by output_values(), not simulator gates.
     */
    void add_outputs(const std::vector< std::pair< std::string, std::string > > & outputs);

    /// Throws away the whole circuit and starts a fresh simulator at time 0.
    void clear();
    /// Back to time 0, keeping the circuit and input values.
    void reset();

    /// Sets an INPUT's value (by its label); takes effect when the simulation next runs or steps.
    void set_input(const std::string & name, bool value);
    /// Runs until nothing is left to do (or an oscillation is detected).
    Simulator::Result run();
    /// Processes one timestep of pending events.
    Simulator::Result step();
    /// Settles the circuit at t = 0 without advancing time (step mode starts here).
    void initialize();
    uint64_t now() const;
    bool idle() const;
    bool is_oscillating() const;

    /// Every net's value by name: @c "0", @c "1", @c "X" or @c "Z".
    QVariantMap net_values() const;
    /// Every OUTPUT's value by label, same strings as net_values().
    QVariantMap output_values() const;

    /// The net called @p name, or nullptr.
    Net * find_net(const std::string & name) const;

    std::vector< Net * > get_nets() const;
    std::vector< Gate * > get_gates() const;

private:
    std::unique_ptr< Simulator > sim_;

    std::unordered_map< std::string, Net * > nets_;
    std::unordered_map< std::string, Input * > inputs_;
    std::unordered_map< std::string, Net * > outputs_;
};

#endif // SIMWRAPPER_H
