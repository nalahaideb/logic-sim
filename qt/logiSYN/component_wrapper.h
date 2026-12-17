/**
 * @file component_wrapper.h
 * @brief Carrier for non-BuiltinGate parts, and the canvas-setting -> core-enum helpers.
 */

#ifndef COMPONENT_WRAPPER_H
#define COMPONENT_WRAPPER_H
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>
#include "FlipFlop.h"
#include "Net.h"
#include "Register.h"
#include "Shifter.h"

/**
 * @struct ComponentWrapper
 * @brief Carries one non-BuiltinGate canvas part from QML to the simulator (flip-flops, latches
 *        and the complex components).
 *
 * Pins are in the core's pin order:
 * | kind                | inputs                                   | outputs              | core header |
 * |---------------------|------------------------------------------|----------------------|-------------|
 * | @c dff / @c tff     | D or T, CLK [, SET, RESET]               | Q, QN                | FlipFlop.h  |
 * | @c jkff / @c srff   | J,K or S,R, CLK [, SET, RESET]           | Q, QN                | FlipFlop.h  |
 * | @c latch            | D, EN                                    | Q, QN                | Latch.h     |
 * | @c adder            | A0..An-1, B0..Bn-1, CIN                  | S0..Sn-1, COUT       | Adder.h     |
 * | @c mux              | D0[..], ..., S0..Sk-1                    | Y0..Yb-1             | Mux.h       |
 * | @c shifter          | D0..Dn-1, S0..Sk-1                       | Y0..Yn-1             | Shifter.h   |
 * | @c register         | D0..Dn-1, CLK, EN, RESET, OE             | Q0..Qn-1             | Register.h  |
 * | @c clock            | (none)                                   | CLK                  | Clock.h     |
 * | @c display          | A, B, C, D, E, F, G, DP                  | (none)               | SegmentDisplay.h |
 */
struct ComponentWrapper
{
    std::string kind;                ///< Lower-case kind, see the table above.
    std::vector< Net * > inputs;     ///< Core pin order.
    std::vector< Net * > outputs;    ///< Core pin order.

    // settings from the canvas (only the ones the kind uses matter)
    std::size_t size = 1;        ///< Adder / shifter / register bits.
    std::size_t width = 2;       ///< Mux data inputs.
    std::size_t bit_width = 1;   ///< Mux bits per data input.
    std::string op = "sll";      ///< Shifter: @c "sll", @c "srl", @c "sra", @c "rol", @c "ror".
    bool falling = false;        ///< Flip-flops / register: load on the falling clock edge.
    std::uint64_t half_period = 10;   ///< Clock: ticks HIGH, then as many LOW (starts LOW).
};

/**
 * @brief Canvas settings -> core enums.
 *
 * Shared by SimWrapper (submit) and CustomLibrary (Module building), so both always build
 * the same parts.
 */
namespace component
{
    /// True for @c "dff", @c "tff", @c "jkff", @c "srff".
    inline bool is_flipflop(const std::string & kind)
    {
        return kind == "dff" || kind == "tff" || kind == "jkff" || kind == "srff";
    }

    /// Flip-flop kind -> FlipFlop::Type (anything else -> D).
    inline FlipFlop::Type flipflop_type(const std::string & kind)
    {
        if (kind == "tff")  return FlipFlop::Type::T;
        if (kind == "jkff") return FlipFlop::Type::JK;
        if (kind == "srff") return FlipFlop::Type::SR;
        return FlipFlop::Type::D;
    }

    /// The canvas "falling edge" setting -> FlipFlop::Edge.
    inline FlipFlop::Edge flipflop_edge(bool falling)
    {
        return falling ? FlipFlop::Edge::Falling : FlipFlop::Edge::Rising;
    }

    /// The canvas "falling edge" setting -> Register::Edge.
    inline Register::Edge register_edge(bool falling)
    {
        return falling ? Register::Edge::Falling : Register::Edge::Rising;
    }

    /// Shifter op @c "srl", @c "sra", @c "rol", @c "ror" -> Shifter::Type (anything else -> SLL).
    inline Shifter::Type shifter_type(const std::string & op)
    {
        if (op == "srl") return Shifter::Type::SRL;
        if (op == "sra") return Shifter::Type::SRA;
        if (op == "rol") return Shifter::Type::ROL;
        if (op == "ror") return Shifter::Type::ROR;
        return Shifter::Type::SLL;
    }
}
#endif // COMPONENT_WRAPPER_H
