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

uint32_t GateWrapper::get_id() const
{
    return id_;
}

BuiltinGate::Type GateWrapper::get_type() const
{
    return type;
}

std::string GateWrapper::get_type_str() const
{
    return BuiltinGate::gateName(type);
}

void GateWrapper::set_id(const uint32_t id)
{
    id_ = id;
}

