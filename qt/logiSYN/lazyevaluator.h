#ifndef LAZYEVALUATOR_H
#define LAZYEVALUATOR_H

#include <cstddef>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>
#include "Types.h"

//one canvas element for lazy evaluation, pins given by net name
struct LazyGate
{
    //lower case: "and", "or", "xor", "nand", "nor", "xnor", "not", "buf",
    //"adder", "mux", "shifter" (evaluated), "dff", "tff", "jkff", "srff", "latch", "register" (never)
    std::string kind;
    std::vector< std::string > inputs;    //core pin order (see storage_wrapper.h)
    std::vector< std::string > outputs;

    //settings of the complex components
    std::size_t size = 1;         //adder / shifter bits
    std::size_t width = 2;        //mux data inputs
    std::size_t bit_width = 1;    //mux bits per data input
    std::string op = "sll";       //shifter: "sll", "srl", "sra", "rol", "ror"
};

/*
    Computes the values the canvas can GUARANTEE without running the event simulator.

    - INPUT nets take the switch value.
    - Storage elements (flip-flops, latch, register) are never evaluated: their outputs are UNKNOWN.
    - Adder, mux and shifter are evaluated as far as their known inputs allow (a sum bit is
      known while every lower bit is, a mux output while the select lines decide it, ...).
      An undriven adder CIN counts as 0, as in the core.
    - Basic gates on a combinational loop (cross-coupled NANDs, a NOT feeding itself, ...)
      are never evaluated either: their outputs are UNKNOWN.
    - Every other basic gate is evaluated once, in topological order, with 4-state logic,
      so UNKNOWN spreads downstream unless a controlling value decides the gate
      (AND/NAND with a 0, OR/NOR with a 1).
    - Floating nets (no driver) and nets with more than one driver are UNKNOWN.

    UNKNOWN in the result means "unevaluated".
*/

class LazyEvaluator
{
public:
    using Values = std::unordered_map< std::string, LogicValue >;

    //inputs (net name, switch value)
    static Values evaluate(const std::vector< std::string > & nets,
                           const std::vector< LazyGate > & gates,
                           const std::vector< std::pair< std::string, bool > > & inputs);

    //true for kinds evaluate() can compute; false for storage / unknown kinds
    static bool is_combinational(const std::string & kind);
};

#endif // LAZYEVALUATOR_H
