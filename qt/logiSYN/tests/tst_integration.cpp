// The real SandboxWindow driving both Sandbox.qml windows (sandbox + custom circuit editor),
// offscreen. Test functions run in order and share one sandbox, like a user session.
#include <QtTest>
#include <QJSValue>
#include <QPointer>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QTimer>
#include "customlibrary.h"
#include "mainwindow.h"
#include "sandboxwindow.h"

namespace
{
void pump()
{
    for (int i = 0; i < 20; ++i)
    {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
    }
}

QQuickWindow * window(const QString & title, QQuickWindow * other = nullptr)
{
    for (QWindow * w : QGuiApplication::topLevelWindows())
        if (auto q = qobject_cast< QQuickWindow * >(w); q && q != other && q->title() == title && q->isVisible())
            return q;
    return nullptr;
}

QVariant plain(QVariant v)
{
    if (v.metaType() == QMetaType::fromType< QJSValue >())
        v = v.value< QJSValue >().toVariant();
    return v;
}

QVariant call(QObject * o, const char * fn, const QVariantList & args = {})
{
    QVariant ret;
    bool ok = false;
    switch (args.size())
    {
    case 0: ok = QMetaObject::invokeMethod(o, fn, Q_RETURN_ARG(QVariant, ret)); break;
    case 1: ok = QMetaObject::invokeMethod(o, fn, Q_RETURN_ARG(QVariant, ret), Q_ARG(QVariant, args[0])); break;
    case 2: ok = QMetaObject::invokeMethod(o, fn, Q_RETURN_ARG(QVariant, ret), Q_ARG(QVariant, args[0]), Q_ARG(QVariant, args[1])); break;
    }
    if (!ok)
        qWarning() << "invoke failed:" << fn;
    return plain(ret);
}

QList< QObject * > parts(QObject * w)
{
    QList< QObject * > r;
    const QJSValue arr = w->property("gates").value< QJSValue >();
    for (int i = 0; i < arr.property("length").toInt(); ++i)
        r << arr.property(i).toQObject();
    return r;
}

QObject * byLabel(QObject * w, const QString & label)
{
    for (QObject * g : parts(w))
        if (g->property("label").toString() == label)
            return g;
    return nullptr;
}

QString level(QObject * w, const QString & label)
{
    QObject * g = byLabel(w, label);
    return g ? g->property("level").toString() : "<missing " + label + ">";
}

QVariantMap library(QObject * w) { return plain(w->property("customLibrary")).toMap(); }

void toggle(QObject * w, const QString & label)
{
    QMetaObject::invokeMethod(w, "toggleInput", Q_ARG(QVariant, QVariant::fromValue(byLabel(w, label))));
}

QVariantMap ref(int g, QString pin) { return { { "gate", g }, { "pin", pin } }; }
QVariantMap part(QString kind, int x, int y, QString label = "", QVariantMap params = {})
{
    return { { "kind", kind }, { "x", x }, { "y", y }, { "label", label }, { "params", params }, { "value", false } };
}
QVariantMap wire(QVariantMap a, QVariantMap b) { return { { "a", a }, { "b", b } }; }
}

class TestIntegration : public QObject
{
    Q_OBJECT
    QTemporaryDir dir_;
    SandboxWindow * sandbox_ = nullptr;
    QPointer< QQuickWindow > main_;

private slots:
    void initTestCase()
    {
        QVERIFY(dir_.isValid());
        qputenv("LOGISYN_CIRCUITS_DIR", dir_.path().toLocal8Bit());
        sandbox_ = new SandboxWindow(this);
        sandbox_->show_window();
        pump();
        main_ = window("Sandbox");
        QVERIFY(main_);
    }

    //the names C++ relies on (invokeMethod / SIGNAL connections) exist on the QML root
    void contract()
    {
        const QMetaObject * mo = main_->metaObject();
        for (const char * fn : { "getNetlist()", "applySimState(QVariant,QVariant,QVariant,QVariant)",
                                 "setCustomLibrary(QVariant,QVariant)", "showMessage(QVariant)", "importLayout(QVariant)" })
            QVERIFY2(mo->indexOfMethod(fn) >= 0, fn);
        for (const char * sig : { "user_submit(QVariant,QVariant,QVariant,QVariant,QString)", "custom_circuit()",
                                  "input_toggled(QString,bool)", "step_requested()", "layout_changed()",
                                  "edit_circuit(QString)", "delete_circuit(QString)",
                                  "editor_done(QString,QVariant,QVariant,QVariant,QVariant)", "editor_cancel()" })
            QVERIFY2(mo->indexOfSignal(sig) >= 0, sig);
        for (const char * prop : { "editorMode", "editName" })
            QVERIFY2(mo->indexOfProperty(prop) >= 0, prop);
    }

    //toolbar "custom circuit" -> editor; build a half adder; Done saves it
    void editorCreatesCircuit()
    {
        QMetaObject::invokeMethod(main_, "custom_circuit");
        pump();
        QQuickWindow * ed = window("Custom circuit: new");
        QVERIFY(ed);
        QCOMPARE(ed->modality(), Qt::ApplicationModal);

        const QVariantMap layout{
            { "gates", QVariantList{ part("INPUT", 40, 100, "A"), part("INPUT", 40, 300, "B"), part("XOR", 300, 100),
                                     part("AND", 300, 300), part("OUTPUT", 600, 100, "S"), part("OUTPUT", 600, 300, "C") } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "Y"), ref(2, "A")), wire(ref(1, "Y"), ref(2, "B")), wire(ref(0, "Y"), ref(3, "A")),
                                     wire(ref(1, "Y"), ref(3, "B")), wire(ref(2, "Y"), ref(4, "A")), wire(ref(3, "Y"), ref(5, "A")) } } };
        call(ed, "importLayout", { layout });
        pump();
        QCOMPARE(parts(ed).size(), 6);

        toggle(ed, "A");     //the editor has its own live preview
        pump();
        QCOMPARE(level(ed, "S"), QString("1"));
        QCOMPARE(level(ed, "C"), QString("0"));

        call(ed, "finishEditor", { QString("half_adder") });
        pump();
        QVERIFY(!window("Custom circuit: new"));
        QVERIFY(QFile::exists(dir_.filePath("half_adder.json")));
        QCOMPARE(library(main_)["half_adder"].toMap()["inputs"].toStringList(), QStringList({ "A", "B" }));
    }

    //place it in the sandbox: preview, then submit (core Module + Simulator::instantiate)
    void customPartSimulates()
    {
        const QVariantMap layout{
            { "gates", QVariantList{ part("INPUT", 40, 100, "X"), part("INPUT", 40, 300, "Z"),
                                     part("CUSTOM", 300, 150, "", { { "name", "half_adder" } }),
                                     part("OUTPUT", 600, 100, "Y0"), part("OUTPUT", 600, 300, "Y1") } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "Y"), ref(2, "A")), wire(ref(1, "Y"), ref(2, "B")),
                                     wire(ref(2, "S"), ref(3, "A")), wire(ref(2, "C"), ref(4, "A")) } } };
        call(main_, "importLayout", { layout });
        pump();
        QCOMPARE(level(main_, "Y0") + level(main_, "Y1"), QString("00"));     //preview 0+0
        toggle(main_, "X");
        toggle(main_, "Z");
        pump();
        QCOMPARE(level(main_, "Y0") + level(main_, "Y1"), QString("01"));     //preview 1+1

        const QVariantMap nl = call(main_, "getNetlist").toMap();
        QMetaObject::invokeMethod(main_, "user_submit", Q_ARG(QVariant, nl["nets"]), Q_ARG(QVariant, nl["gates"]),
                                  Q_ARG(QVariant, nl["inputs"]), Q_ARG(QVariant, nl["outputs"]), Q_ARG(QString, "instant"));
        pump();
        QVERIFY(main_->property("simStatus").toString() != "preview");
        QCOMPARE(level(main_, "Y0") + level(main_, "Y1"), QString("01"));     //simulated 1+1
        QVERIFY2(main_->property("evaluating").toBool(), "submitted: hover windows are off");
        toggle(main_, "Z");
        pump();
        QCOMPARE(level(main_, "Y0") + level(main_, "Y1"), QString("10"));     //simulated 1+0
    }

    //Edit...: rename port C -> CARRY; the placed copy follows by port name (Y1's wire comes loose)
    void editRenamesPort()
    {
        QMetaObject::invokeMethod(main_, "edit_circuit", Q_ARG(QString, "half_adder"));
        pump();
        QQuickWindow * ed = window("Custom circuit: half_adder");
        QVERIFY(ed);
        QCOMPARE(parts(ed).size(), 6);
        QMetaObject::invokeMethod(ed, "renamePort", Q_ARG(QVariant, QVariant::fromValue(byLabel(ed, "C"))),
                                  Q_ARG(QVariant, QString("CARRY")));
        call(ed, "finishEditor", { QString("half_adder") });
        pump();
        QVERIFY(!window("Custom circuit: half_adder"));
        QFile f(dir_.filePath("half_adder.json"));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QVERIFY(f.readAll().contains("CARRY"));
        QCOMPARE(library(main_)["half_adder"].toMap()["outputs"].toStringList(), QStringList({ "S", "CARRY" }));
        const QString y1 = level(main_, "Y1");
        QVERIFY2(y1 == "?" || y1 == "X", qPrintable(y1));
    }

    //a new SandboxWindow (= app restart) loads the saved circuit
    void restartLoadsFromDisk()
    {
        SandboxWindow second;
        second.show_window();
        pump();
        QQuickWindow * w = window("Sandbox", main_);
        QVERIFY(w);
        QVERIFY(library(w).contains("half_adder"));
    }

    //delete: blocked while placed (QML), then removes the file and the menu entry
    void deleteCircuit()
    {
        main_->setProperty("message", QString());
        call(main_, "requestDelete", { QString("half_adder") });
        QVERIFY(main_->property("message").toString().startsWith("Remove the 1 placed"));
        call(main_, "clearAll");
        pump();
        QVERIFY2(!main_->property("evaluating").toBool(), "layout changed: back to the preview, hover on");
        QMetaObject::invokeMethod(main_, "delete_circuit", Q_ARG(QString, "half_adder"));
        pump();
        QVERIFY(!QFile::exists(dir_.filePath("half_adder.json")));
        QVERIFY(!library(main_).contains("half_adder"));
    }

    //a custom circuit with a 4-bit input port, built in the editor (bus INPUT -> SPLITTER -> ANDs),
    //used in the sandbox with a 4-bit INPUT: preview and submit agree
    void busCustomCircuit()
    {
        QMetaObject::invokeMethod(main_, "custom_circuit");
        pump();
        QQuickWindow * ed = window("Custom circuit: new");
        QVERIFY(ed);
        const QVariantMap layout{
            { "gates", QVariantList{ part("INPUT", 40, 100, "A", { { "bits", 4 } }), part("SPLITTER", 200, 60, "", { { "bits", 4 } }),
                                     part("AND", 380, 60), part("AND", 380, 200), part("AND", 560, 120),
                                     part("OUTPUT", 760, 120, "Y") } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "Y"), ref(1, "D")),
                                     wire(ref(1, "D0"), ref(2, "A")), wire(ref(1, "D1"), ref(2, "B")),
                                     wire(ref(1, "D2"), ref(3, "A")), wire(ref(1, "D3"), ref(3, "B")),
                                     wire(ref(2, "Y"), ref(4, "A")), wire(ref(3, "Y"), ref(4, "B")),
                                     wire(ref(4, "Y"), ref(5, "A")) } } };
        call(ed, "importLayout", { layout });
        pump();
        call(ed, "finishEditor", { QString("and4") });
        pump();
        QVERIFY2(!window("Custom circuit: new"), "saved");
        QCOMPARE(library(main_)["and4"].toMap()["inputWidths"].toList(), QVariantList({ 4 }));

        const QVariantMap use{
            { "gates", QVariantList{ part("INPUT", 40, 100, "X", { { "bits", 4 } }), part("CUSTOM", 300, 100, "", { { "name", "and4" } }),
                                     part("OUTPUT", 600, 100, "Z") } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "Y"), ref(1, "A")), wire(ref(1, "Y"), ref(2, "A")) } } };
        call(main_, "importLayout", { use });
        pump();
        QObject * x = byLabel(main_, "X");
        QMetaObject::invokeMethod(main_, "setInputValue", Q_ARG(QVariant, QVariant::fromValue(x)), Q_ARG(QVariant, 15));
        pump();
        QCOMPARE(level(main_, "Z"), QString("1"));          //preview: 1111 -> 1
        const QVariantMap nl = call(main_, "getNetlist").toMap();
        QMetaObject::invokeMethod(main_, "user_submit", Q_ARG(QVariant, nl["nets"]), Q_ARG(QVariant, nl["gates"]),
                                  Q_ARG(QVariant, nl["inputs"]), Q_ARG(QVariant, nl["outputs"]), Q_ARG(QString, "instant"));
        pump();
        QCOMPARE(level(main_, "Z"), QString("1"));          //simulated
        QMetaObject::invokeMethod(main_, "setInputValue", Q_ARG(QVariant, QVariant::fromValue(x)), Q_ARG(QVariant, 7));
        pump();
        QCOMPARE(level(main_, "Z"), QString("0"));          //simulated, 0111 -> 0 (bit inputs toggled one by one)
        call(main_, "clearAll");
        pump();
        QMetaObject::invokeMethod(main_, "delete_circuit", Q_ARG(QString, "and4"));
        pump();
    }

    //CLOCK -> T flip-flop (T = 1) in the sandbox: no preview value; in step mode the clock and Q change
    //from step to step; in instant mode the run never goes idle ("running")
    void clockDrivesFlipFlop()
    {
        call(main_, "clearAll");
        pump();
        const QVariantMap layout{
            { "gates", QVariantList{ part("CLOCK", 40, 100, "", { { "halfPeriod", 2 } }), part("INPUT", 40, 300, "T"),
                                     part("TFF", 300, 150), part("OUTPUT", 600, 60, "C"), part("OUTPUT", 600, 200, "Q") } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "CLK"), ref(2, "CLK")), wire(ref(1, "Y"), ref(2, "T")),
                                     wire(ref(0, "CLK"), ref(3, "A")), wire(ref(2, "Q"), ref(4, "A")) } } };
        call(main_, "importLayout", { layout });
        toggle(main_, "T");
        pump();
        QCOMPARE(level(main_, "C"), QString("?"));      //preview: a clock has no settled value

        const QVariantMap nl = call(main_, "getNetlist").toMap();
        QCOMPARE(nl["gates"].toList().size(), 2);       //the clock and the flip-flop
        QMetaObject::invokeMethod(main_, "user_submit", Q_ARG(QVariant, nl["nets"]), Q_ARG(QVariant, nl["gates"]),
                                  Q_ARG(QVariant, nl["inputs"]), Q_ARG(QVariant, nl["outputs"]), Q_ARG(QString, "step"));
        pump();
        QSet< QString > clock, q;
        for (int i = 0; i < 12; ++i)
        {
            QMetaObject::invokeMethod(main_, "step_requested");
            pump();
            clock << level(main_, "C");
            q << level(main_, "Q");
        }
        QVERIFY2(clock.contains("0") && clock.contains("1"), qPrintable(QStringList(clock.values()).join(",")));
        QVERIFY2(q.contains("0") && q.contains("1"), qPrintable(QStringList(q.values()).join(",")));

        QMetaObject::invokeMethod(main_, "user_submit", Q_ARG(QVariant, nl["nets"]), Q_ARG(QVariant, nl["gates"]),
                                  Q_ARG(QVariant, nl["inputs"]), Q_ARG(QVariant, nl["outputs"]), Q_ARG(QString, "instant"));
        pump();
        QCOMPARE(main_->property("simStatus").toString(), QString("running"));
        call(main_, "clearAll");
        pump();
    }

    //an 8-bit INPUT into a DISPLAY: submit builds the core 8-segment display (nothing skipped), and the
    //display lights B, C and DP for 0b10000110 ("1.")
    void displaySimulates()
    {
        call(main_, "clearAll");
        pump();
        QVariantMap in = part("INPUT", 40, 100, "X", { { "bits", 8 } });
        in["value"] = 0b10000110;
        const QVariantMap layout{
            { "gates", QVariantList{ in, part("DISPLAY", 300, 100) } },
            { "junctions", QVariantList() },
            { "wires", QVariantList{ wire(ref(0, "Y"), ref(1, "SEG")) } } };
        call(main_, "importLayout", { layout });
        pump();

        QTest::failOnWarning(QRegularExpression("wrap_components|add_components"));    //the display must not be skipped
        const QVariantMap nl = call(main_, "getNetlist").toMap();
        QMetaObject::invokeMethod(main_, "user_submit", Q_ARG(QVariant, nl["nets"]), Q_ARG(QVariant, nl["gates"]),
                                  Q_ARG(QVariant, nl["inputs"]), Q_ARG(QVariant, nl["outputs"]), Q_ARG(QString, "instant"));
        pump();
        QCOMPARE(main_->property("simStatus").toString(), QString("idle"));
        QObject * digit = parts(main_).at(1)->findChild< QObject * >("digitSymbol");
        QVERIFY(digit);
        QCOMPARE(plain(digit->property("values")).toStringList(), QStringList({ "0", "1", "1", "0", "0", "0", "0", "1" }));
        call(main_, "clearAll");
        pump();
    }

    //QML's live name hints and the C++ check on save must reject the same names
    void reservedNamesMatch()
    {
        QStringList qml = plain(main_->property("reservedNames")).toStringList();
        QStringList cpp = CustomLibrary::reserved_names();
        qml.sort();
        cpp.sort();
        QCOMPARE(qml, cpp);
    }

    //the start menu owns the Sandbox: destroying it closes the Sandbox and an open editor
    void menuOwnsSandboxWindows()
    {
        auto * menu = new MainWindow;
        QMetaObject::invokeMethod(menu, "on_sandbox_button_clicked");
        pump();
        QPointer< QQuickWindow > sandbox = window("Sandbox", main_);
        QVERIFY(sandbox);
        QMetaObject::invokeMethod(sandbox, "custom_circuit");
        pump();
        QPointer< QQuickWindow > editor = window("Custom circuit: new");
        QVERIFY(editor);
        delete menu;
        pump();
        QVERIFY(!sandbox);
        QVERIFY(!editor);
    }

    //closing the start menu (or Quit) ends the app even while the Sandbox is open
    void closingMenuQuitsApp()
    {
        MainWindow menu;
        menu.show();
        QMetaObject::invokeMethod(&menu, "on_sandbox_button_clicked");
        pump();
        QTimer::singleShot(0, &menu, [&menu] { menu.close(); });
        QTimer watchdog;
        watchdog.setSingleShot(true);
        bool timed_out = false;
        connect(&watchdog, &QTimer::timeout, this, [&timed_out] { timed_out = true; QCoreApplication::exit(1); });
        watchdog.start(5000);
        const int rc = QApplication::exec();
        QVERIFY(!timed_out);
        QCOMPARE(rc, 0);
    }
};

QTEST_MAIN(TestIntegration)
#include "tst_integration.moc"
