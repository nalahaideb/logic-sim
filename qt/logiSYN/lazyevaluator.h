/**
 * @file lazyevaluator.h
 * @brief The canvas live preview: values that are guaranteed without running the simulator.
 */

#ifndef LAZYEVALUATOR_H
#define LAZYEVALUATOR_H

#include <cstddef>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>
#include "Types.h"

/**
 * @struct LazyGate
 * @brief One canvas part for the preview, with its pins given by net name.
 */
struct LazyGate
{
    /// Lower case: @c "and", @c "or", @c "xor", @c "nand", @c "nor", @c "xnor", @c "not", @c "buf",
    /// @c "adder", @c "mux", @c "shifter" (evaluated), @c "dff", @c "tff", @c "jkff", @c "srff",
    /// @c "latch", @c "register", @c "clock" (never evaluated).
    std::string kind;
    std::vector< std::string > inputs;    ///< Core pin order (see component_wrapper.h).
    std::vector< std::string > outputs;   ///< Core pin order.

    // settings of the complex components
    std::size_t size = 1;         ///< Adder / shifter bits.
    std::size_t width = 2;        ///< Mux data inputs.
    std::size_t bit_width = 1;    ///< Mux bits per data input.
    std::string op = "sll";       ///< Shifter: @c "sll", @c "srl", @c "sra", @c "rol", @c "ror".
};

/**
 * @class LazyEvaluator
 * @brief Computes the values the canvas can @e guarantee without running the event simulator.
 *
 * - INPUT nets take the switch value.
 * - Storage elements (flip-flops, latch, register) and clocks are never evaluated: their outputs
 *   are UNKNOWN (a clock has no settled value).
 * - Adder, mux and shifter are evaluated as far as their known inputs allow (a sum bit is
 *   known while every lower bit is, a mux output while the select lines decide it, ...).
 *   An undriven adder CIN counts as 0, as in the core.
 * - Basic gates on a combinational loop (cross-coupled NANDs, a NOT feeding itself, ...)
 *   are never evaluated either: their outputs are UNKNOWN.
 * - Every other basic gate is evaluated once, in topological order, with 4-state logic,
 *   so UNKNOWN spreads downstream unless a controlling value decides the gate
 *   (AND/NAND with a 0, OR/NOR with a 1).
 * - Floating nets (no driver) and nets with more than one driver are UNKNOWN.
 *
 * UNKNOWN in the result means "unevaluated".
 */
class LazyEvaluator
{
public:
    using Values = std::unordered_map< std::string, LogicValue >;   ///< Net name -> value.

    /**
     * @brief Evaluates a canvas.
     * @param nets   Every net name (each gets an entry in the result).
     * @param gates  Every part.
     * @param inputs INPUT items as (net name, switch value) pairs.
     * @return A value per net: HIGH / LOW where guaranteed, UNKNOWN everywhere else.
     */
    static Values evaluate(const std::vector< std::string > & nets,
                           const std::vector< LazyGate > & gates,
                           const std::vector< std::pair< std::string, bool > > & inputs);

    /**
     * @brief True for the kinds evaluate() computes (basic gates, adder, mux, shifter);
     *        false for storage elements and unknown kinds.
     */
    static bool is_combinational(const std::string & kind);
};

#endif // LAZYEVALUATOR_H
