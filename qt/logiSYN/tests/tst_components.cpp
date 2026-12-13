// The non-BuiltinGate parts: the real simulator (SimWrapper) and the canvas preview
// (LazyEvaluator) must agree wherever the preview shows a value.
#include <QtTest>
#include "lazyevaluator.h"
#include "simwrapper.h"

namespace
{
struct Case
{
    ComponentWrapper part;                                     // inputs / outputs filled from the names below
    std::vector< std::string > ins, outs;                    // net names, in the core's pin order
    std::vector< std::pair< std::string, bool > > inputs;    // driven nets and their values
};

QString str(LogicValue v)
{
    return v == LogicValue::HIGH ? "1" : v == LogicValue::LOW ? "0" : "?";
}

// output values from the simulator (after `later` input changes) and from the preview
std::pair< QStringList, QStringList > run(Case c, const std::vector< std::pair< std::string, bool > > & later = {})
{
    SimWrapper sim;
    sim.clear();
    QStringList names;
    for (auto & n : c.ins) names << QString::fromStdString(n);
    for (auto & n : c.outs) names << QString::fromStdString(n);
    sim.add_nets(names);
    for (auto & n : c.ins) c.part.inputs.push_back(sim.find_net(n));
    for (auto & n : c.outs) c.part.outputs.push_back(sim.find_net(n));
    sim.add_components({ c.part });
    std::vector< InputWrapper > iw;
    for (auto & [n, v] : c.inputs) iw.push_back({ n, n, v });
    sim.add_inputs(iw);
    sim.run();
    for (auto & [n, v] : later) { sim.set_input(n, v); sim.run(); }
    const QVariantMap nv = sim.net_values();
    QStringList simulated;
    for (auto & n : c.outs) simulated << nv[QString::fromStdString(n)].toString();

    std::vector< std::string > nets = c.ins;
    nets.insert(nets.end(), c.outs.begin(), c.outs.end());
    LazyGate g;
    g.kind = c.part.kind; g.inputs = c.ins; g.outputs = c.outs;
    g.size = c.part.size; g.width = c.part.width; g.bit_width = c.part.bit_width; g.op = c.part.op;
    auto values = LazyEvaluator::evaluate(nets, { g }, c.inputs);
    QStringList preview;
    for (auto & n : c.outs) preview << str(values[n]);
    return { simulated, preview };
}
}

class TestComponents : public QObject
{
    Q_OBJECT
private slots:
    void adder_2bit_cinUnconnected()
    {
        Case c; c.part.kind = "adder"; c.part.size = 2;
        c.ins = { "a0", "a1", "b0", "b1", "cin" }; c.outs = { "s0", "s1", "cout" };
        c.inputs = { { "a0", true }, { "a1", true }, { "b0", false }, { "b1", true } };    // 3 + 2
        auto [s, p] = run(c);
        QCOMPARE(s, QStringList({ "1", "0", "1" }));    // 5
        QCOMPARE(p, s);
    }

    void mux_4to1()
    {
        Case c; c.part.kind = "mux"; c.part.width = 4; c.part.bit_width = 1;
        c.ins = { "d0", "d1", "d2", "d3", "s0", "s1" }; c.outs = { "y" };
        c.inputs = { { "d0", false }, { "d1", true }, { "d2", true }, { "d3", false }, { "s0", true }, { "s1", false } };
        auto [s, p] = run(c);
        QCOMPARE(s, QStringList({ "1" }));
        QCOMPARE(p, s);

        Case loose = c;
        loose.inputs.pop_back();     // S1 unconnected: D1 and D3 disagree -> unknown in both
        auto [s2, p2] = run(loose);
        QVERIFY(s2[0] != "0" && s2[0] != "1");
        QCOMPARE(p2, QStringList({ "?" }));
    }

    void shifter_sraAndRol()
    {
        Case c; c.part.kind = "shifter"; c.part.size = 4; c.part.op = "sra";
        c.ins = { "d0", "d1", "d2", "d3", "s0", "s1" }; c.outs = { "y0", "y1", "y2", "y3" };
        c.inputs = { { "d0", false }, { "d1", false }, { "d2", false }, { "d3", true }, { "s0", true }, { "s1", false } };
        auto [s, p] = run(c);                           // 1000 >>a 1 = 1100
        QCOMPARE(s, QStringList({ "0", "0", "1", "1" }));
        QCOMPARE(p, s);
        c.part.op = "rol";                              // 1000 rol 1 = 0001
        auto [s2, p2] = run(c);
        QCOMPARE(s2, QStringList({ "1", "0", "0", "0" }));
        QCOMPARE(p2, s2);
    }

    void register_loadsOnEdge()
    {
        Case c; c.part.kind = "register"; c.part.size = 4;
        c.ins = { "d0", "d1", "d2", "d3", "clk", "en", "rst", "oe" }; c.outs = { "q0", "q1", "q2", "q3" };
        c.inputs = { { "d0", true }, { "d1", false }, { "d2", true }, { "d3", true }, { "clk", false } };
        auto [s, p] = run(c, { { "clk", true } });
        QCOMPARE(s, QStringList({ "1", "0", "1", "1" }));
        QCOMPARE(p, QStringList({ "?", "?", "?", "?" }));    // sequential: never previewed
    }

    void jkFlipFlop_set()
    {
        Case c; c.part.kind = "jkff";
        c.ins = { "j", "k", "clk" }; c.outs = { "q", "qn" };
        c.inputs = { { "j", true }, { "k", false }, { "clk", false } };
        auto [s, p] = run(c, { { "clk", true } });
        QCOMPARE(s, QStringList({ "1", "0" }));
    }

    void tFlipFlop_fallingEdge()
    {
        Case c; c.part.kind = "tff"; c.part.falling = true;
        c.ins = { "t", "clk", "set", "reset" }; c.outs = { "q", "qn" };
        c.inputs = { { "t", true }, { "clk", false }, { "set", false }, { "reset", true } };
        auto [s, p] = run(c, { { "reset", false }, { "clk", true } });
        QCOMPARE(s, QStringList({ "0", "1" }));                 // rising edge: no change
        auto [s2, p2] = run(c, { { "reset", false }, { "clk", true }, { "clk", false } });
        QCOMPARE(s2, QStringList({ "1", "0" }));                // falling edge: toggles
    }

    void dFlipFlopAndLatch()
    {
        Case d; d.part.kind = "dff";
        d.ins = { "d", "clk" }; d.outs = { "q", "qn" };
        d.inputs = { { "d", true }, { "clk", false } };
        auto [s, p] = run(d, { { "clk", true } });
        QCOMPARE(s, QStringList({ "1", "0" }));

        Case l; l.part.kind = "latch";
        l.ins = { "d", "en" }; l.outs = { "q", "qn" };
        l.inputs = { { "d", true }, { "en", true } };
        auto [s2, p2] = run(l);
        QCOMPARE(s2, QStringList({ "1", "0" }));
        QCOMPARE(p2, QStringList({ "?", "?" }));
    }

    // a clock starts LOW and switches every half period, forever; the preview never shows a value
    void clock_togglesEveryHalfPeriod()
    {
        SimWrapper sim;
        sim.clear();
        sim.add_nets({ "clk" });
        ComponentWrapper c; c.kind = "clock"; c.half_period = 3;
        c.outputs = { sim.find_net("clk") };
        sim.add_components({ c });
        sim.initialize();
        QMap< quint64, QString > at;                    // the clock's level after each step, by time
        for (int i = 0; i < 20 && sim.now() <= 9; ++i)
        {
            sim.step();
            at[sim.now()] = sim.net_values()["clk"].toString();
        }
        QCOMPARE(at.value(0), QString("0"));
        QCOMPARE(at.value(3), QString("1"));
        QCOMPARE(at.value(6), QString("0"));
        QCOMPARE(at.value(9), QString("1"));
        QVERIFY2(!sim.idle(), "a clock never goes quiet");

        LazyGate g; g.kind = "clock"; g.outputs = { "clk" };
        QCOMPARE(str(LazyEvaluator::evaluate({ "clk" }, { g }, {})["clk"]), QString("?"));
    }
};

QTEST_GUILESS_MAIN(TestComponents)
#include "tst_components.moc"
