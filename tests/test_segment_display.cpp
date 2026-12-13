#include <cstddef>
#include <string>
#include <vector>
#include "SegmentDisplay.h"
#include "Simulator.h"
#include "TestFramework.h"

namespace
{
    constexpr LogicValue L = LogicValue::LOW;
    constexpr LogicValue H = LogicValue::HIGH;
    constexpr LogicValue X = LogicValue::UNKNOWN;
    constexpr LogicValue Z = LogicValue::HIGHZ;

    /// Segment patterns for 0..9, bit 0 = A ... bit 6 = G.
    constexpr unsigned kDigits[10] = {
        0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F};

    /// Display with an Input on every segment pin.
    struct Bench
    {
        Simulator sim;
        std::vector<Input*> seg;
        SegmentDisplay* disp = nullptr;

        explicit Bench(bool decimal_point)
        {
            std::vector<Net*> ins;
            for (std::size_t i = 0; i < (decimal_point ? 8u : 7u); ++i)
            {
                ins.push_back(&sim.addNet());
                seg.push_back(&sim.addInput(ins.back()));
            }
            disp = &sim.addSegmentDisplay(ins, "disp", decimal_point);
            sim.runUntilIdle();
        }

        /// Drives segment i from bit i of @p pattern.
        void show(unsigned pattern)
        {
            for (std::size_t i = 0; i < seg.size(); ++i)
                sim.setInput(*seg[i], toLogic((pattern >> i) & 1));
            sim.runUntilIdle();
        }
    };
} // namespace

TEST(segment_display_seven_segment_shows_digits)
{
    Bench b(false);
    CHECK(!b.disp->hasDecimalPoint());
    CHECK_EQ(b.disp->segmentCount(), std::size_t{7});
    CHECK_EQ(b.disp->numOutputs(), std::size_t{0});

    for (unsigned d = 0; d < 10; ++d)
    {
        b.show(kDigits[d]);
        CHECK_EQ(b.disp->litMask(), kDigits[d]);
    }

    b.show(kDigits[2]);                   // A, B, D, E, G
    CHECK_EQ(b.disp->segment(0), H);      // A
    CHECK_EQ(b.disp->segment(2), L);      // C
    CHECK_EQ(b.disp->segment(6), H);      // G
}

TEST(segment_display_eight_segment_decimal_point)
{
    Bench b(true);
    CHECK(b.disp->hasDecimalPoint());
    CHECK_EQ(b.disp->segmentCount(), std::size_t{8});

    b.show(kDigits[8] | 0x80);            // "8."
    CHECK_EQ(b.disp->litMask(), 0xFFu);
    CHECK_EQ(b.disp->segment(7), H);

    b.show(kDigits[8]);
    CHECK_EQ(b.disp->segment(7), L);
    CHECK_EQ(b.disp->litMask(), 0x7Fu);
}

TEST(segment_display_reports_unknown_and_floating)
{
    Simulator sim;
    Net& a = sim.addNet("a");
    Net& b = sim.addNet("b");             // no driver: floats
    Input& in_a = sim.addInput(&a, "in_a", X);
    SegmentDisplay& disp = sim.addSegmentDisplay({&a, &b});   // C..G padded
    sim.runUntilIdle();

    CHECK_EQ(disp.segmentCount(), std::size_t{7});
    CHECK_EQ(disp.segment(0), X);
    CHECK_EQ(disp.segment(1), Z);
    CHECK_EQ(disp.segment(6), Z);         // unconnected pin
    CHECK_EQ(disp.litMask(), 0u);         // neither counts as lit

    sim.setInput(in_a, H);
    sim.runUntilIdle();
    CHECK_EQ(disp.litMask(), 1u);
}

TEST(segment_display_follows_its_nets_with_no_delay_of_its_own)
{
    // Segment A driven through a NOT gate.
    Simulator sim;
    Net& in = sim.addNet("in");
    Net& a = sim.addNet("a");
    Input& sw = sim.addInput(&in, "sw", H);
    sim.addGate(BuiltinGate::Type::NOT, {&in}, {&a});
    SegmentDisplay& disp = sim.addSegmentDisplay({&a});
    sim.runUntilIdle();
    CHECK_EQ(disp.segment(0), L);

    sim.setInput(sw, L);
    sim.step();                           // input applied; NOT not yet
    CHECK_EQ(disp.segment(0), L);
    sim.step();                           // NOT output changes
    CHECK_EQ(disp.segment(0), H);
    CHECK(sim.idle());                    // the display added no events
}

TEST(segment_display_rejects_extra_pins_and_bad_index)
{
    Simulator sim;
    std::vector<Net*> pins;
    for (int i = 0; i < 8; ++i) pins.push_back(&sim.addNet());

    CHECK_THROWS(sim.addSegmentDisplay(pins));             // 8 pins, no DP
    SegmentDisplay& disp = sim.addSegmentDisplay(pins, "", true);
    CHECK_THROWS(disp.segment(8));

    pins.push_back(&sim.addNet());
    CHECK_THROWS(sim.addSegmentDisplay(pins, "", true));   // 9 pins
    CHECK_EQ(sim.gateCount(), std::size_t{1});             // failed ones not kept
}

TEST(segment_display_type_names)
{
    Simulator sim;
    SegmentDisplay& seven = sim.addSegmentDisplay({});
    SegmentDisplay& eight = sim.addSegmentDisplay({}, "", true);
    CHECK_EQ(std::string(seven.typeName()), std::string("sevenseg"));
    CHECK_EQ(std::string(eight.typeName()), std::string("eightseg"));
    CHECK_EQ(seven.getName(), std::string("sevenseg0"));
    CHECK_EQ(eight.getName(), std::string("eightseg1"));
}
