// CustomLibrary: files, names, dependencies, and nested circuits in the simulator and the preview.
#include <QtTest>
#include <QTemporaryDir>
#include "customlibrary.h"
#include "simwrapper.h"

namespace
{
QVariantMap port(QString n, QString net) { return { { "name", n }, { "net", net } }; }
QVariantMap gate(QString t, QStringList i, QStringList o)
{
    return { { "type", t }, { "inputs", i }, { "outputs", o }, { "params", QVariantMap() } };
}
QVariantMap custom(QString name, QVariantMap pins, QStringList i = {}, QStringList o = {})
{
    return { { "type", "CUSTOM" }, { "params", QVariantMap{ { "name", name } } }, { "pins", pins }, { "inputs", i }, { "outputs", o } };
}

QVariantMap halfAdder(QString carry = "C")
{
    QVariantMap d;
    d["name"] = "half_adder";
    d["inputs"] = QVariantList{ port("A", "a"), port("B", "b") };
    d["outputs"] = QVariantList{ port("S", "n0"), port(carry, "n1") };
    d["netlist"] = QVariantMap{ { "nets", QStringList{ "a", "b", "n0", "n1", "n2", "n3" } },
                                { "gates", QVariantList{ gate("XOR", { "a", "b" }, { "n0" }), gate("AND", { "a", "b" }, { "n1" }) } } };
    d["layout"] = QVariantMap();
    return d;
}

// two half adders + OR; uses half_adder's ports by name
QVariantMap fullAdder()
{
    QVariantMap d;
    d["name"] = "full_adder";
    d["inputs"] = QVariantList{ port("A", "a"), port("B", "b"), port("CIN", "cin") };
    d["outputs"] = QVariantList{ port("S", "n2"), port("COUT", "n4") };
    d["netlist"] = QVariantMap{ { "nets", QStringList{ "a", "b", "cin", "n0", "n1", "n2", "n3", "n4" } },
        { "gates", QVariantList{
            custom("half_adder", { { "A", "a" }, { "B", "b" }, { "S", "n0" }, { "C", "n1" } }, { "a", "b" }, { "n0", "n1" }),
            custom("half_adder", { { "A", "n0" }, { "B", "cin" }, { "S", "n2" }, { "C", "n3" } }, { "n0", "cin" }, { "n2", "n3" }),
            gate("OR", { "n1", "n3" }, { "n4" }) } } };
    d["layout"] = QVariantMap();
    return d;
}
}

class TestCustomLibrary : public QObject
{
    Q_OBJECT
    QTemporaryDir dir_;

private slots:
    void initTestCase()
    {
        QVERIFY(dir_.isValid());
        qputenv("LOGISYN_CIRCUITS_DIR", dir_.path().toLocal8Bit());
        QCOMPARE(CustomLibrary::circuits_dir(), dir_.path());
    }

    void init()
    {
        //each test starts from an empty folder
        QDir d(dir_.path());
        for (const QString & f : d.entryList({ "*.json" }, QDir::Files))
            d.remove(f);
    }

    void saveAndReload()
    {
        CustomLibrary lib;
        lib.load_all();
        QVERIFY(lib.names().isEmpty());
        QCOMPARE(lib.save(halfAdder()), QString());
        QVERIFY(QFile::exists(dir_.filePath("half_adder.json")));
        QCOMPARE(lib.save(fullAdder()), QString());

        CustomLibrary fresh;
        fresh.load_all();
        QCOMPARE(fresh.names().size(), 2);
        QCOMPARE(fresh.input_ports("full_adder"), QStringList({ "A", "B", "CIN" }));
        QCOMPARE(fresh.library_for_qml()["full_adder"].toMap()["deps"].toStringList(), QStringList({ "half_adder" }));
        const QVariantMap parts = fresh.library_for_qml()["full_adder"].toMap()["parts"].toMap();
        QCOMPARE(parts, QVariantMap({ { "half_adder", 2 }, { "OR", 1 } }));
        QCOMPARE(fresh.library_for_qml()["half_adder"].toMap()["parts"].toMap(), QVariantMap({ { "XOR", 1 }, { "AND", 1 } }));
    }

    void nameRules_data()
    {
        QTest::addColumn< QString >("name");
        for (const char * bad : { "nand", "Adder", "SLL", "bufif1", "1abc", "has space", "", "half_adder", "HALF_ADDER" })
            QTest::newRow(bad[0] ? bad : "(empty)") << QString(bad);
    }
    void nameRules()
    {
        QFETCH(QString, name);
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QVERIFY2(!lib.validate_name(name).isEmpty(), qPrintable("accepted: " + name));
    }

    void nameRules_allowed()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.validate_name("my_alu2"), QString());
        QCOMPARE(lib.validate_name("half_adder", "half_adder"), QString());     //editing keeps its name
    }

    void dependenciesAndCycles()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        QCOMPARE(lib.dependents("half_adder"), QStringList({ "full_adder" }));
        QVERIFY(!lib.remove("half_adder").isEmpty());                          //still used

        QVariantMap cyclic = halfAdder();
        QVariantMap nl = cyclic["netlist"].toMap();
        QVariantList gates = nl["gates"].toList();
        gates.push_back(custom("full_adder", {}));
        nl["gates"] = gates;
        cyclic["netlist"] = nl;
        QVERIFY(!lib.save(cyclic, "half_adder").isEmpty());                   //would contain itself

        QCOMPARE(lib.remove("full_adder"), QString());
        QCOMPARE(lib.remove("half_adder"), QString());
        QVERIFY(!QFile::exists(dir_.filePath("half_adder.json")));
    }

    //every row of the nested full adder, through the core Module (submit) and flatten (preview)
    void fullAdderTruthTable_data()
    {
        QTest::addColumn< int >("row");
        for (int r = 0; r < 8; ++r)
            QTest::newRow(qPrintable(QString::number(r, 2).rightJustified(3, '0'))) << r;
    }
    void fullAdderTruthTable()
    {
        QFETCH(int, row);
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        const bool a = row & 1, b = row & 2, c = row & 4;
        const int sum = int(a) + int(b) + int(c);
        const QVariantMap entry = custom("full_adder", { { "A", "x" }, { "B", "y" }, { "CIN", "z" }, { "S", "s" }, { "COUT", "co" } });

        SimWrapper sim;
        sim.clear();
        sim.add_nets({ "x", "y", "z", "s", "co" });
        std::vector< Net * > ins, outs;
        for (const auto & p : lib.input_ports("full_adder")) ins.push_back(sim.find_net(entry["pins"].toMap()[p].toString().toStdString()));
        for (const auto & p : lib.output_ports("full_adder")) outs.push_back(sim.find_net(entry["pins"].toMap()[p].toString().toStdString()));
        sim.add_instance(*lib.module("full_adder"), ins, outs, "fa0");
        sim.add_inputs({ { "X", "x", a }, { "Y", "y", b }, { "Z", "z", c } });
        sim.run();
        const QVariantMap nv = sim.net_values();
        QCOMPARE(nv["s"].toString(), QString::number(sum & 1));
        QCOMPARE(nv["co"].toString(), QString::number(sum >> 1));

        std::vector< LazyGate > gates;
        std::vector< std::string > nets{ "x", "y", "z", "s", "co" };
        QVERIFY(lib.flatten(entry, "fa0", gates, nets));
        auto values = LazyEvaluator::evaluate(nets, gates, { { "x", a }, { "y", b }, { "z", c } });
        QCOMPARE(values["s"], (sum & 1) ? LogicValue::HIGH : LogicValue::LOW);
        QCOMPARE(values["co"], (sum >> 1) ? LogicValue::HIGH : LogicValue::LOW);
    }

    //bus ports: a 4-bit input A, 1-bit output Y = A0 & A1 & A2 & A3 (and4)
    void busPorts_data()
    {
        QTest::addColumn< int >("value");
        for (int v : { 0, 7, 11, 15 })
            QTest::newRow(qPrintable(QString::number(v))) << v;
    }
    void busPorts()
    {
        QFETCH(int, value);
        QVariantMap d;
        d["name"] = "and4";
        d["inputs"] = QVariantList{ QVariantMap{ { "name", "A" }, { "net", "a" }, { "bits", 4 },
                                                 { "nets", QStringList{ "a[0]", "a[1]", "a[2]", "a[3]" } } } };
        d["outputs"] = QVariantList{ port("Y", "y") };
        d["netlist"] = QVariantMap{ { "nets", QStringList{ "a[0]", "a[1]", "a[2]", "a[3]", "n0", "n1", "y" } },
            { "gates", QVariantList{ gate("AND", { "a[0]", "a[1]" }, { "n0" }), gate("AND", { "a[2]", "a[3]" }, { "n1" }),
                                     gate("AND", { "n0", "n1" }, { "y" }) } } };
        d["layout"] = QVariantMap();
        CustomLibrary lib;
        QCOMPARE(lib.save(d), QString());
        QCOMPARE(lib.input_ports("and4"), QStringList({ "A[0]", "A[1]", "A[2]", "A[3]" }));
        QCOMPARE(lib.output_ports("and4"), QStringList({ "Y" }));
        const QVariantMap q = lib.library_for_qml()["and4"].toMap();
        QCOMPARE(q["inputs"].toStringList(), QStringList({ "A" }));
        QCOMPARE(q["inputWidths"].toList(), QVariantList({ 4 }));
        QCOMPARE(q["outputWidths"].toList(), QVariantList({ 1 }));

        const QString expected = value == 15 ? "1" : "0";
        const QVariantMap pins{ { "A[0]", "x0" }, { "A[1]", "x1" }, { "A[2]", "x2" }, { "A[3]", "x3" }, { "Y", "out" } };
        SimWrapper sim;
        sim.clear();
        sim.add_nets({ "x0", "x1", "x2", "x3", "out" });
        std::vector< Net * > ins, outs;
        for (const auto & p : lib.input_ports("and4")) ins.push_back(sim.find_net(pins[p].toString().toStdString()));
        for (const auto & p : lib.output_ports("and4")) outs.push_back(sim.find_net(pins[p].toString().toStdString()));
        sim.add_instance(*lib.module("and4"), ins, outs, "u0");
        std::vector< InputWrapper > iw;
        std::vector< std::pair< std::string, bool > > lazyIn;
        for (int k = 0; k < 4; ++k)
        {
            const bool bit = (value >> k) & 1;
            iw.push_back({ "X" + std::to_string(k), "x" + std::to_string(k), bit });
            lazyIn.emplace_back("x" + std::to_string(k), bit);
        }
        sim.add_inputs(iw);
        sim.run();
        QCOMPARE(sim.net_values()["out"].toString(), expected);

        std::vector< LazyGate > gates;
        std::vector< std::string > nets{ "x0", "x1", "x2", "x3", "out" };
        QVERIFY(lib.flatten(custom("and4", pins), "u0", gates, nets));
        auto values = LazyEvaluator::evaluate(nets, gates, lazyIn);
        QCOMPARE(values["out"], value == 15 ? LogicValue::HIGH : LogicValue::LOW);

        QVariantMap bad = d;
        QVariantList ins2 = bad["inputs"].toList();
        QVariantMap a = ins2[0].toMap();
        a["bits"] = 40;
        ins2[0] = a;
        bad["inputs"] = ins2;
        QVERIFY(!lib.save(bad, "and4").isEmpty());          //over 32 bits
    }

    //a clock inside a custom circuit: EN gates it to Y. Simulated, Y follows the clock while EN = 1;
    //the preview shows "?" then (a clock has no settled value) but 0 while EN = 0
    void clockInside()
    {
        QVariantMap clock = gate("CLOCK", {}, { "c" });
        clock["params"] = QVariantMap{ { "halfPeriod", 2 } };
        QVariantMap d;
        d["name"] = "blinker";
        d["inputs"] = QVariantList{ port("EN", "en") };
        d["outputs"] = QVariantList{ port("Y", "y") };
        d["netlist"] = QVariantMap{ { "nets", QStringList{ "en", "c", "y" } },
                                    { "gates", QVariantList{ clock, gate("AND", { "c", "en" }, { "y" }) } } };
        d["layout"] = QVariantMap();
        CustomLibrary lib;
        QCOMPARE(lib.save(d), QString());

        SimWrapper sim;
        sim.clear();
        sim.add_nets({ "x", "out" });
        sim.add_instance(*lib.module("blinker"), { sim.find_net("x") }, { sim.find_net("out") }, "b0");
        sim.add_inputs({ { "X", "x", true } });
        sim.initialize();
        QSet< QString > seen;
        for (int i = 0; i < 40 && sim.now() < 12; ++i)
        {
            sim.step();
            seen << sim.net_values()["out"].toString();
        }
        QVERIFY2(seen.contains("0") && seen.contains("1"), qPrintable(QStringList(seen.values()).join(",")));

        const QVariantMap pins{ { "EN", "x" }, { "Y", "out" } };
        for (const bool en : { true, false })
        {
            std::vector< LazyGate > gates;
            std::vector< std::string > nets{ "x", "out" };
            QVERIFY(lib.flatten(custom("blinker", pins), "b0", gates, nets));
            auto values = LazyEvaluator::evaluate(nets, gates, { { "x", en } });
            QCOMPARE(values["out"], en ? LogicValue::UNKNOWN : LogicValue::LOW);
        }
    }

    //the inner circuit's ports change after the outer one was saved: still builds, missing port unconnected
    void innerPortsChanged()
    {
        CustomLibrary lib;
        QCOMPARE(lib.save(halfAdder()), QString());
        QCOMPARE(lib.save(fullAdder()), QString());
        QCOMPARE(lib.save(halfAdder("CARRY"), "half_adder"), QString());
        try { lib.module("full_adder"); }
        catch (const std::exception & e) { QFAIL(e.what()); }
        std::vector< LazyGate > g;
        std::vector< std::string > n;
        QVERIFY(lib.flatten(custom("full_adder", { { "A", "x" } }), "fa", g, n));
    }
};

QTEST_GUILESS_MAIN(TestCustomLibrary)
#include "tst_customlibrary.moc"
