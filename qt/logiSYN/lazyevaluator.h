#ifndef LAZYEVALUATOR_H
#define LAZYEVALUATOR_H

#include <string>
#include <unordered_map>
#include <utility>
#include <vector>
#include "Types.h"

//one canvas element for lazy evaluation, pins given by net name
struct LazyGate
{
    //lower case: "and", "or", "xor", "nand", "nor", "xnor", "not", "buf", "dff", "latch"
    std::string kind;
    std::vector< std::string > inputs;
    std::vector< std::string > outputs;
};

/*
    Computes the values the canvas can GUARANTEE without running the event simulator.

    - INPUT nets take the switch value.
    - Storage elements (dff, latch) are never evaluated: their outputs are UNKNOWN.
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
