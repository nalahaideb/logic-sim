/**
 * @file SegmentDisplay.h
 * @author Sebastian Paulus
 * @date 2026/12/13
 * @brief 7-segment display, or 8-segment with a decimal point.
 */

#ifndef SEGMENTDISPLAY_H
#define SEGMENTDISPLAY_H

#include <cstddef>
#include <string>
#include <vector>
#include "Gate.h"
#include "Types.h"

/**
 * @class SegmentDisplay
 * @brief Shows the values on its input pins as the segments of one digit.
 *
 * One class covers both displays: the constructor's @c decimal_point flag
 * picks a 7-segment display or an 8-segment one (7 segments plus DP).
 *
 * Pin layout, one input per segment:
 *  - inputs:  {A, B, C, D, E, F, G}, then DP if hasDecimalPoint()
 *  - outputs: none
 *
 * Segments use the usual lettering:
 * @verbatim
      --A--
     |     |
     F     B
     |     |
      --G--
     |     |
     E     C
     |     |
      --D--  .DP
   @endverbatim
 *
 * Trailing pins may be omitted; they are padded with unconnected pins, like
 * Mux and Register.
 *
 * Behaviour:
 *  - Active high: HIGH lights a segment, LOW turns it off.
 *  - The display is a sink: it drives nothing and has no delay, so it never
 *    adds events. segment() reads the net on the pin when called, so it
 *    always shows the current value.
 *  - A GUI can redraw the display whenever a change listener reports one of
 *    its input nets, or simply after every run.
 *
 * Unknown values:
 *  - UNKNOWN and HIGHZ (floating or unconnected) are reported as they are,
 *    so a GUI can draw them differently (e.g. dimmed or red).
 *  - litMask() counts them as off.
 *
 * @code
 *   // 8-segment display: pins A..G, then DP.
 *   SegmentDisplay& disp = sim.addSegmentDisplay(pins, "digit0", true);
 *   sim.runUntilIdle();
 *   for (std::size_t i = 0; i < disp.segmentCount(); ++i)
 *       drawSegment(i, disp.segment(i));   // GUI code
 * @endcode
 */
class SegmentDisplay : public Gate
{
public:
    /**
     * @brief Builds the display and wires it into the netlist.
     *
     * @param inputs        One pin per segment, A first, then DP if
     *                      @p decimal_point is set. nullptr leaves a pin
     *                      unconnected.
     * @param name          Descriptive name (diagnostics, GUI).
     * @param decimal_point false: 7-segment display; true: 8-segment display
     *                      with a decimal point.
     *
     * @throws std::invalid_argument if more pins are given than the display
     *         has segments.
     */
    SegmentDisplay(std::vector<Net*> inputs,
                   std::string name,
                   bool decimal_point = false);

    /// @brief Tells whether this is the 8-segment version.
    /// @return The decimal_point flag passed to the constructor.
    bool hasDecimalPoint() const { return decimal_point_; }

    /// @brief Number of segments, which is also the number of input pins.
    /// @return 8 with a decimal point, otherwise 7.
    std::size_t segmentCount() const { return numInputs(); }

    /**
     * @brief Current value of one segment.
     *
     * @param index 0..6 for A..G, 7 for DP.
     * @return HIGH (lit) or LOW (off); UNKNOWN or HIGHZ if that is what the
     *         net carries, and HIGHZ if the pin is unconnected.
     * @throws std::out_of_range if @p index is not below segmentCount().
     */
    LogicValue segment(std::size_t index) const { return inputValue(index); }

    /**
     * @brief Every lit segment as one bit pattern, handy for comparing with
     *        a table of digits.
     * @return Bit i set if segment i is HIGH (bit 0 = A, bit 7 = DP).
     */
    unsigned litMask() const;

    /// @brief A display has no logic stages.
    /// @return 0.
    uint32_t intrinsicStages() const override { return 0; }

    /// @brief Type name used in diagnostics, generated gate names and the GUI.
    /// @return "sevenseg", or "eightseg" with a decimal point.
    const char* typeName() const override;

    /// @brief A display drives nothing, so it has no delay to set.
    /// @return false.
    bool usesTimingModel() const override { return false; }

    /**
     * @brief Does nothing: a display has no outputs. segment() reads the
     *        input nets directly instead.
     * @param out Empty.
     */
    void computeOutputs(std::vector<LogicValue>& out) override;

private:
    bool decimal_point_; ///< 8-segment version, with a DP pin.
};

#endif
