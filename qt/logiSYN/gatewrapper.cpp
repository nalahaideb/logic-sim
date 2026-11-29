/**
 * @file gatewrapper.cpp
 * @brief GateWrapper accessors.
 */

#include "gatewrapper.h"

std::vector< Net * > GateWrapper::get_inputs() const
{
    return input_wires;
}

std::vector< Net * > GateWrapper::get_outputs() const
{
    return output_wires;
}

std::string GateWrapper::get_name() const
{
    return name;
}

BuiltinGate::Type GateWrapper::get_type() const
{
    return type;
}

std::string GateWrapper::get_type_str() const
{
    return BuiltinGate::gateName(type);
}

