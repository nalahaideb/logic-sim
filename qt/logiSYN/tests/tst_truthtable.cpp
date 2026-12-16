// Truth tables for custom circuits: contents and delay, the simulator results against the expanded
// circuit, inertial timing, X / Z inputs, which circuits get a table, and the 4-worker build.
#include <QtTest>
#include <QTemporaryDir>
#include <utility>
#include "customlibrary.h"
#include "simwrapper.h"
#include "truthtable.h"

namespace
{
QVariantMap port(QString n, QString net) { return { { "name", n }, { "net", net } }; }
QVariantMap bus(QString n, QString net, int bits)
{
    QStringList nets;
    for (int i = 0; i < bits; ++i)
        nets << net + "[" + QString::number(i) + "]";
    return { { "name", n }, { "net", net }, { "bits", bits }, { "nets", nets } };
}
QVariantMap gate(QString t, QStringList i, QStringList o)
{
    return { { "type", t }, { "inputs", i }, { "outputs", o }, { "params", QVariantMap() } };
}
QVariantMap custom(QString name, QVariantMap pins)
{
    return { { "type", "CUSTOM" }, { "params", QVariantMap{ { "name", name } } }, { "pins", pins },
             { "inputs", QStringList() }, { "outputs", QStringList() } };
}
QVariantMap circuit(QString name, QVariantList inputs, QVariantList outputs, QVariantList gates)
{
    return { { "name", name }, { "inputs", inputs }, { "outputs", outputs },
             { "netlist", QVariantMap{ { "nets", QStringList() }, { "gates", gates } } }, { "layout", QVariantMap() } };
}

QVariantMap halfAdder(QString sumGate = "XOR")
{
    return circuit("half_adder", { port("A", "a"), port("B", "b") }, { port("S", "n0"), port("C", "n1") },
                   { gate(sumGate, { "a", "b" }, { "n0" }), gate("AND", { "a", "b" }, { "n1" }) });
}

// two half adders + OR
QVariantMap fullAdder()
{
    return circuit("full_adder", { port("A", "a"), port("B", "b"), port("CIN", "cin") }, { port("S", "n2"), port("COUT", "n4") },
                   { custom("half_adder", { { "A", "a" }, { "B", "b" }, { "S", "n0" }, { "C", "n1" } }),
                     custom("half_adder", { { "A", "n0" }, { "B", "cin" }, { "S", "n2" }, { "C", "n3" } }),
                     gate("OR", { "n1", "n3" }, { "n4" }) });
}

QVariantMap and2() { return circuit("and2", { port("A", "a"), port("B", "b") }, { port("Y", "y") }, { gate("AND", { "a", "b" }, { "y" }) }); }

// P = parity of all 12 bits, M = A[10] & A[11] (differs between quarters), L = A[0] | A[1]
QVariantMap mix12()
{
    QVariantList g;
    QString acc = "a[0]";
    for (int i = 1; i < 12; ++i)
    {
        const QString out = i == 11 ? "p" : "x" + QString::number(i);
        g << gate("XOR", { acc, "a[" + QString::number(i) + "]" }, { out });
        acc = out;
    }
    g << gate("AND", { "a[10]", "a[11]" }, { "m" }) << gate("OR", { "a[0]", "a[1]" }, { "l" });
    return circuit("mix12", { bus("A", "a", 12) }, { port("P", "p"), port("M", "m"), port("L", "l") }, g);
}

LogicValue lv(int bit) { return bit ? LogicValue::HIGH : LogicValue::LOW; }

/// A Simulator with one placeholder for @p table, an Input per input pin, and every output change logged.
struct Bench
{
    Simulator sim;
    std::vector< Input * > in;
    std::vector< Net * > out;
    std::vector< std::pair< std::size_t, uint64_t > > changes;   //(output, time)

    explicit Bench(std::shared_ptr< const TruthTable > table)
    {
        std::vector< Net * > ins;
        for (std::size_t i = 0; i < table->inputs(); ++i)
        {
            Net & n = sim.addNet("i" + std::to_string(i));
            ins.push_back(&n);
            in.push_back(&sim.addInput(&n, "drive" + std::to_string(i)));
        }
        for (std::size_t o = 0; o < table->outputs(); ++o)
            out.push_back(&sim.addNet("o" + std::to_string(o)));
        sim.emplace< TruthTableGate >(table, ins, out, "u");
        sim.addChangeListener([this](const Net & n, LogicValue, uint64_t t) {
            for (std::size_t o = 0; o < out.size(); ++o)
                if (&n == out[o])
                    changes.emplace_back(o, t);
        });
    }
};
}

class TestTruthTable : public QObject
{
    Q_OBJECT
    QTemporaryDir dir_;

private slots:
    void initTestCase()
    {
        QVERIFY(dir_.isValid());
        qputenv("LOGISYN_CIRCUITS_DIR", dir_.path().toLocal8Bit());
    }

    void init()
    {
        QDir d(dir_.path());
        for (const QString & f : d.entryList({ "*.json" }, QDir::Files))
            d.remove(f);
    }

    //k = 3, m = 2, every row, and n = 6: a -> ha0.xor -> buf -> ha1.and -> buf -> OR -> buf
    void fullAdderContents()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        const auto t = lib.table("full_adder");
        QVERIFY(t);
        QCOMPARE(t->inputs(), std::size_t(3));
        QCOMPARE(t->outputs(), std::size_t(2));
        QCOMPARE(t->delay(), uint64_t(6));
        for (std::size_t row = 0; row < 8; ++row)
        {
            const int sum = int(row & 1) + int((row >> 1) & 1) + int((row >> 2) & 1);
            QCOMPARE(t->at(row, 0), lv(sum & 1));
            QCOMPARE(t->at(row, 1), lv(sum >> 1));
        }
        QCOMPARE(lib.table("full_adder"), t);        //cached, shared by every copy
    }

    //every row: the placeholder settles where the expanded circuit does, and its outputs change
    //exactly n ticks after the inputs
    void matchesExpanded_data()
    {
        QTest::addColumn< int >("row");
        for (int r = 0; r < 8; ++r)
            QTest::newRow(qPrintable(QString::number(r, 2).rightJustified(3, '0'))) << r;
    }
    void matchesExpanded()
    {
        QFETCH(int, row);
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        const auto table = lib.table("full_adder");
        QVERIFY(table);

        QString expanded[2], tabled[2];
        for (const bool use_table : { false, true })
        {
            SimWrapper sim;
            sim.clear();
            sim.add_nets({ "x", "y", "z", "s", "co" });
            const std::vector< Net * > ins{ sim.find_net("x"), sim.find_net("y"), sim.find_net("z") };
            const std::vector< Net * > outs{ sim.find_net("s"), sim.find_net("co") };
            if (use_table)
                sim.add_table_part(table, ins, outs, "fa0");
            else
                sim.add_instance(*lib.module("full_adder"), ins, outs, "fa0");
            sim.add_inputs({ { "X", "x", bool(row & 1) }, { "Y", "y", bool(row & 2) }, { "Z", "z", bool(row & 4) } });
            QCOMPARE(sim.run(), Simulator::Result::Idle);
            QString * r = use_table ? tabled : expanded;
            r[0] = sim.net_values()["s"].toString();
            r[1] = sim.net_values()["co"].toString();
            if (use_table)
                QCOMPARE(sim.get_gates().size(), std::size_t(4));    //3 inputs + 1 placeholder
        }
        QCOMPARE(tabled[0], expanded[0]);
        QCOMPARE(tabled[1], expanded[1]);

        //from all-zero to this row at t = T: every output change lands at exactly T + n
        Bench b(table);
        QCOMPARE(b.sim.runUntilIdle(), Simulator::Result::Idle);
        const uint64_t T = b.sim.now();
        b.changes.clear();
        for (std::size_t i = 0; i < 3; ++i)
            if ((row >> i) & 1)
                b.sim.setInput(*b.in[i], LogicValue::HIGH);
        QCOMPARE(b.sim.runUntilIdle(), Simulator::Result::Idle);
        for (const auto & [o, time] : b.changes)
            QCOMPARE(time, T + table->delay());
    }

    //inertial: X rises at T (S -> 1), Y rises at T + 2 (S -> 0, COUT -> 1), less than n = 6 apart.
    //The first result is dropped: S never changes, only COUT, at T + 2 + n
    void inertial()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        const auto table = lib.table("full_adder");
        Bench b(table);
        QCOMPARE(b.sim.runUntilIdle(), Simulator::Result::Idle);
        const uint64_t T = b.sim.now() + 10;
        b.changes.clear();
        b.sim.scheduleInput(*b.in[0], LogicValue::HIGH, T);
        b.sim.scheduleInput(*b.in[1], LogicValue::HIGH, T + 2);
        QCOMPARE(b.sim.runUntilIdle(), Simulator::Result::Idle);
        QCOMPARE(b.changes.size(), std::size_t(1));
        QCOMPARE(b.changes[0], std::make_pair(std::size_t(1), T + 2 + table->delay()));
    }

    //an X or Z input makes every output X: AND with B unconnected, even when A = 0
    void unknownInput()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(and2()), QString());
        const auto t = lib.table("and2");
        QVERIFY(t);
        SimWrapper sim;
        sim.clear();
        sim.add_nets({ "x", "out" });
        sim.add_table_part(t, { sim.find_net("x"), nullptr }, { sim.find_net("out") }, "u");
        sim.add_inputs({ { "X", "x", false } });
        sim.run();
        QCOMPARE(sim.net_values()["out"].toString(), QString("X"));
    }

    //a part on the rejected list keeps a circuit (and every circuit holding it) expanded
    void rejectedParts_data()
    {
        QTest::addColumn< QString >("type");
        for (const char * t : { "DFF", "TFF", "JKFF", "SRFF", "LATCH", "REGISTER", "CLOCK" })
            QTest::newRow(t) << QString(t);
    }
    void rejectedParts()
    {
        QFETCH(QString, type);
        QVariantMap part = type == "CLOCK" ? gate("CLOCK", {}, { "k" }) : gate(type, { "d", "c" }, { "q" });
        if (type == "CLOCK")
            part["params"] = QVariantMap{ { "halfPeriod", 2 } };
        else if (type == "REGISTER")
            part["params"] = QVariantMap{ { "size", 1 } };
        QVariantList gates{ part };
        if (type == "CLOCK")
            gates << gate("AND", { "k", "d" }, { "q" });
        CustomLibrary lib;
        QCOMPARE(lib.save(circuit("inner", { port("D", "d"), port("C", "c") }, { port("Q", "q") }, gates)), QString());
        QCOMPARE(lib.save(circuit("outer", { port("D", "d"), port("C", "c") }, { port("Q", "q") },
                                  { custom("inner", { { "D", "d" }, { "C", "c" }, { "Q", "q" } }) })), QString());
        QVERIFY(!lib.table("inner"));
        QVERIFY(!lib.table("outer"));
    }

    //a loop (cross-coupled NANDs) or more than 16 input bits: no table
    void otherRejects()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(circuit("srlatch", { port("S", "s"), port("R", "r") }, { port("Q", "q") },
                                  { gate("NAND", { "s", "qn" }, { "q" }), gate("NAND", { "r", "q" }, { "qn" }) })), QString());
        QVERIFY(!lib.table("srlatch"));
        QCOMPARE(lib.save(circuit("w17", { bus("A", "a", 17) }, { port("Y", "y") }, { gate("AND", { "a[0]", "a[1]" }, { "y" }) })), QString());
        QVERIFY(!lib.table("w17"));
    }

    //the 4 workers (one quarter each) fill every row of a 12-input table correctly
    void quarters()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(mix12()), QString());
        const auto t = lib.table("mix12");
        QVERIFY(t);
        QCOMPARE(t->rows(), std::size_t(4096));
        for (std::size_t row = 0; row < t->rows(); ++row)
        {
            int parity = 0;
            for (int i = 0; i < 12; ++i)
                parity ^= (row >> i) & 1;
            QCOMPARE(t->at(row, 0), lv(parity));
            QCOMPARE(t->at(row, 1), lv(((row >> 10) & 1) && ((row >> 11) & 1)));
            QCOMPARE(t->at(row, 2), lv((row & 1) || ((row >> 1) & 1)));
        }
    }

    //saving a changed circuit drops its table and those of the circuits holding it
    void invalidation()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        const auto before = lib.table("full_adder");
        QVERIFY(before);
        QCOMPARE(lib.save(halfAdder("XNOR"), "half_adder"), QString());
        const auto after = lib.table("full_adder");
        QVERIFY(after);
        QVERIFY(after != before);
        QCOMPARE(lib.table("half_adder")->at(0, 0), LogicValue::HIGH);     //XNOR(0, 0)
    }
};

QTEST_GUILESS_MAIN(TestTruthTable)
#include "tst_truthtable.moc"
