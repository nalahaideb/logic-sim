/**
 * @file gatewrapper.h
 * @brief Carrier for one BuiltinGate from the canvas.
 */

#ifndef GATEWRAPPER_H
#define GATEWRAPPER_H
#include <string>
#include <vector>
#include "Net.h"
#include "BuiltinGate.h"

/**
 * @class GateWrapper
 * @brief Plain data carrier (QML -> SimWrapper) for one BuiltinGate: and, or, nand, ...
 *
 * Only for the core's BuiltinGate class. Other parts use ComponentWrapper
 * (component_wrapper.h); custom circuits use CustomLibrary. Not a QObject / QML type.
 */
class GateWrapper
{
public:
    GateWrapper(const std::vector< Net * > & inputs, const std::vector< Net * > & outputs,
                const BuiltinGate::Type t, const std::string n ="")
        :input_wires(inputs), output_wires(outputs), name(n), type(t)
    {}
    std::vector< Net * > get_inputs() const;
    std::vector< Net * > get_outputs() const;
    std::string get_name() const;
    BuiltinGate::Type get_type() const;
    /// Lower-case Verilog keyword of the type (@c "nand"), for messages.
    std::string get_type_str() const;
private:
    std::vector< Net * > input_wires;
    std::vector< Net * > output_wires;
    std::string name;
    BuiltinGate::Type type;
};

#endif // GATEWRAPPER_H
