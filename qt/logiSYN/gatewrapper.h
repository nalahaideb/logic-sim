#ifndef GATEWRAPPER_H
#define GATEWRAPPER_H
#include <string>
#include <vector>
#include "Net.h"
#include "BuiltinGate.h"

//ONLY FOR "BuiltinGate" CLASS FROM LOGIC-SIM, SEE "CircuitWrapper"
//FOR USER-DEFINED GATE COLLECTIONS
//plain data carrier (QML -> SimWrapper), not a QObject / QML type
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
    uint32_t get_id() const;
    BuiltinGate::Type get_type() const;
    std::string get_type_str() const;
    void set_id(const uint32_t id);
private:
    std::vector< Net * > input_wires;
    std::vector< Net * > output_wires;
    std::string name;
    uint32_t id_ = 0;
    BuiltinGate::Type type;
};

#endif // GATEWRAPPER_H
