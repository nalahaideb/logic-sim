/**
 * @file customlibrary.cpp
 * @brief CustomLibrary: circuit files, name rules, Module building and preview flattening.
 */

#include "customlibrary.h"
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSet>
#include <stdexcept>
#include "Adder.h"
#include "BuiltinGate.h"
#include "Clock.h"
#include "Mux.h"
#include "Register.h"
#include "Shifter.h"

#ifndef LOGISYN_DEFAULT_CIRCUITS_DIR
#define LOGISYN_DEFAULT_CIRCUITS_DIR "circuits"
#endif

namespace
{
    /// Deepest nesting of custom circuits that module() / flatten() follow before giving up.
    const int max_depth = 32;

    /// Parts that keep a circuit from becoming a truth table: they hold state (flip-flops,
    /// latch, register), so the same inputs can give different outputs, or run on their own (clock).
    const QStringList not_tabled = { "DFF", "TFF", "JKFF", "SRFF", "LATCH", "REGISTER", "CLOCK" };
}

const QStringList & CustomLibrary::reserved_names()
{
    static const QStringList r = {
        "and", "nand", "or", "nor", "xor", "xnor", "not", "buf",
        "bufif0", "bufif1", "notif0", "notif1", "pullup", "pulldown",
        "adder", "mux", "shifter", "register", "dff", "tff", "jkff", "srff", "latch",
        "sll", "srl", "sra", "rol", "ror", "input", "output", "custom", "clock", "module", "splitter", "merger",
        "display"
    };
    return r;
}

//===========================================================================
// storage
//===========================================================================
QString CustomLibrary::circuits_dir()
{
    const QByteArray env = qgetenv("LOGISYN_CIRCUITS_DIR");
    if (!env.isEmpty())
        return QString::fromLocal8Bit(env);
#ifdef LOGISYN_PORTABLE
    // inside an AppImage the program folder is a read-only mount: use the folder holding
    // the .AppImage file instead ($APPIMAGE is set by the AppImage runtime)
    const QByteArray appimage = qgetenv("APPIMAGE");
    if (!appimage.isEmpty())
        return QFileInfo(QString::fromLocal8Bit(appimage)).absolutePath() + QStringLiteral("/circuits");
    if (QCoreApplication::instance())
        return QCoreApplication::applicationDirPath() + QStringLiteral("/circuits");
#endif
    return QStringLiteral(LOGISYN_DEFAULT_CIRCUITS_DIR);
}

void CustomLibrary::load_all()
{
    defs_.clear();
    modules_.clear();
    tables_.clear();
    QDir dir(circuits_dir());
    if (!dir.exists())
        return;
    for (const QString & file : dir.entryList({ "*.json" }, QDir::Files, QDir::Name))
    {
        QFile f(dir.filePath(file));
        if (!f.open(QIODevice::ReadOnly))
        {
            qWarning() << "[CustomLibrary::load_all]: cannot read" << f.fileName();
            continue;
        }
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &err);
        const QVariantMap def = doc.toVariant().toMap();
        const QString name = def.value("name").toString();
        if (err.error != QJsonParseError::NoError || name.isEmpty()
                || !def.contains("netlist") || !def.contains("inputs") || !def.contains("outputs"))
        {
            qWarning() << "[CustomLibrary::load_all]: skipping malformed" << f.fileName() << err.errorString();
            continue;
        }
        defs_.insert(name, def);
    }
}

bool CustomLibrary::contains(const QString & name) const
{
    return defs_.contains(name);
}

QVariantMap CustomLibrary::get(const QString & name) const
{
    return defs_.value(name);
}

QStringList CustomLibrary::names() const
{
    return defs_.keys();
}

QString CustomLibrary::validate_name(const QString & name, const QString & editing) const
{
    static const QRegularExpression pattern("^[A-Za-z][A-Za-z0-9_]{0,31}$");
    if (name.isEmpty())
        return "Give the circuit a name.";
    if (!pattern.match(name).hasMatch())
        return "Names start with a letter and use only letters, digits and _ (max 32).";
    const QString lower = name.toLower();
    if (reserved_names().contains(lower) || BuiltinGate::typeFromName(lower.toStdString()))
        return "\"" + name + "\" is a built-in part name.";
    if (!editing.isEmpty() && name == editing)
        return QString();
    for (const QString & other : defs_.keys())
        if (other.compare(name, Qt::CaseInsensitive) == 0)
            return "A custom circuit called \"" + other + "\" already exists.";
    return QString();
}

QStringList CustomLibrary::direct_deps(const QVariantMap & def) const
{
    QStringList deps;
    for (const QVariant & v : def.value("netlist").toMap().value("gates").toList())
    {
        const QVariantMap g = v.toMap();
        if (g.value("type").toString() == "CUSTOM")
        {
            const QString sub = g.value("params").toMap().value("name").toString();
            if (!deps.contains(sub))
                deps.push_back(sub);
        }
    }
    return deps;
}

QStringList CustomLibrary::dependents(const QString & name) const
{
    QStringList result;
    QStringList todo{ name };
    while (!todo.isEmpty())
    {
        const QString cur = todo.takeFirst();
        for (auto it = defs_.cbegin(); it != defs_.cend(); ++it)
            if (!result.contains(it.key()) && it.key() != name && direct_deps(it.value()).contains(cur))
            {
                result.push_back(it.key());
                todo.push_back(it.key());
            }
    }
    return result;
}

QString CustomLibrary::save(const QVariantMap & def_in, const QString & editing)
{
    QVariantMap def = def_in;
    const QString name = def.value("name").toString();
    const QString problem = validate_name(name, editing);
    if (!problem.isEmpty())
        return problem;
    if (def.value("inputs").toList().isEmpty() || def.value("outputs").toList().isEmpty())
        return "A circuit needs at least one INPUT and one OUTPUT.";

    //ports: unique names
    QSet< QString > ports;
    for (const char * key : { "inputs", "outputs" })
        for (const QVariant & p : def.value(key).toList())
        {
            const QString pn = p.toMap().value("name").toString();
            //case-insensitive: INPUT nets are named after the lower-cased port name
            if (pn.isEmpty() || ports.contains(pn.toLower()))
                return "Port names must be unique and not empty (\"" + pn + "\").";
            const int bits = p.toMap().value("bits", 1).toInt();
            if (bits < 1 || bits > 32)
                return "Port \"" + pn + "\" must be 1 to 32 bits wide.";
            ports.insert(pn.toLower());
        }

    //dependencies: must exist, and must not lead back to this circuit
    for (const QString & dep : direct_deps(def))
    {
        if (!defs_.contains(dep))
            return "It uses \"" + dep + "\", which no longer exists.";
        if (dep == name || dependents(name).contains(dep))
            return "\"" + dep + "\" contains \"" + name + "\": a circuit can't contain itself.";
    }

    def["format"] = 1;
    QDir dir(circuits_dir());
    if (!dir.exists() && !QDir().mkpath(dir.absolutePath()))
        return "Cannot create the folder " + dir.absolutePath();
    QFile f(dir.filePath(name + ".json"));
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return "Cannot write " + f.fileName();
    f.write(QJsonDocument::fromVariant(def).toJson(QJsonDocument::Indented));
    f.close();

    defs_.insert(name, def);
    modules_.clear();       //nested modules may have changed
    tables_.clear();
    return QString();
}

QString CustomLibrary::remove(const QString & name)
{
    if (!defs_.contains(name))
        return "No custom circuit called \"" + name + "\".";
    const QStringList users = dependents(name);
    if (!users.isEmpty())
        return "\"" + name + "\" is used by " + users.join(", ") + ".";
    QFile f(QDir(circuits_dir()).filePath(name + ".json"));
    if (f.exists() && !f.remove())
        return "Cannot delete " + f.fileName();
    defs_.remove(name);
    modules_.clear();
    tables_.clear();
    return QString();
}

QList< QPair< QString, QString > > CustomLibrary::port_bits(const QVariantMap & def, const char * key)
{
    QList< QPair< QString, QString > > r;
    for (const QVariant & v : def.value(key).toList())
    {
        const QVariantMap p = v.toMap();
        const QString name = p.value("name").toString();
        const int bits = p.value("bits", 1).toInt();
        if (bits <= 1)
        {
            r.append({ name, p.value("net").toString() });
            continue;
        }
        const QStringList nets = p.value("nets").toStringList();
        for (int i = 0; i < bits; ++i)
            r.append({ name + "[" + QString::number(i) + "]",
                       i < nets.size() ? nets[i] : p.value("net").toString() + "[" + QString::number(i) + "]" });
    }
    return r;
}

QStringList CustomLibrary::input_ports(const QString & name) const
{
    QStringList r;
    for (const auto & bit : port_bits(defs_.value(name), "inputs"))
        r << bit.first;
    return r;
}

QStringList CustomLibrary::output_ports(const QString & name) const
{
    QStringList r;
    for (const auto & bit : port_bits(defs_.value(name), "outputs"))
        r << bit.first;
    return r;
}

QVariantMap CustomLibrary::library_for_qml() const
{
    QVariantMap lib;
    for (auto it = defs_.cbegin(); it != defs_.cend(); ++it)
    {
        QVariantMap e;
        //ports as the canvas shows them: one pin per port, with its width
        for (const char * key : { "inputs", "outputs" })
        {
            QStringList names;
            QVariantList widths;
            for (const QVariant & v : it.value().value(key).toList())
            {
                names << v.toMap().value("name").toString();
                widths << v.toMap().value("bits", 1).toInt();
            }
            e[key] = names;
            e[QString(key) == "inputs" ? "inputWidths" : "outputWidths"] = widths;
        }
        e["deps"] = direct_deps(it.value());
        //what it is made of, for the hover window: part kind (or custom circuit name) -> count
        QVariantMap parts;
        for (const QVariant & v : it.value().value("netlist").toMap().value("gates").toList())
        {
            const QVariantMap g = v.toMap();
            const QString type = g.value("type").toString();
            const QString key = type == "CUSTOM" ? g.value("params").toMap().value("name").toString() : type;
            parts[key] = parts.value(key, 0).toInt() + 1;
        }
        e["parts"] = parts;
        lib.insert(it.key(), e);
    }
    return lib;
}

//===========================================================================
// shared helpers
//===========================================================================
std::string CustomLibrary::component_kind(const QString & kind)
{
    static const QStringList kinds = { "DFF", "TFF", "JKFF", "SRFF", "LATCH",
                                       "ADDER", "MUX", "SHIFTER", "REGISTER", "CLOCK", "DISPLAY" };
    return kinds.contains(kind) ? kind.toLower().toStdString() : std::string();
}

void CustomLibrary::read_params(const QVariantMap & params, ComponentWrapper & s)
{
    s.size = params.value("size", 1).toUInt();
    s.width = params.value("width", 2).toUInt();
    s.bit_width = params.value("bits", 1).toUInt();
    s.op = params.value("op", "SLL").toString().toLower().toStdString();
    s.falling = params.value("falling", false).toBool();
    s.half_period = params.value("halfPeriod", 10).toULongLong();
}

LazyGate CustomLibrary::lazy_gate(const QVariantMap & entry, const std::function< std::string(const QString &) > & net)
{
    const QString kind = entry.value("type").toString();
    LazyGate g;
    const std::string component = component_kind(kind);
    g.kind = component.empty() ? kind.toLower().toStdString() : component;
    ComponentWrapper params;
    read_params(entry.value("params").toMap(), params);
    g.size = params.size;
    g.width = params.width;
    g.bit_width = params.bit_width;
    g.op = params.op;
    for (const auto & n : entry.value("inputs").toStringList())
        g.inputs.push_back(net(n));
    for (const auto & n : entry.value("outputs").toStringList())
        g.outputs.push_back(net(n));
    return g;
}

//===========================================================================
// core Module (submit)
//===========================================================================
std::shared_ptr< const Module > CustomLibrary::module(const QString & name) const
{
    QStringList stack;
    return build_module(name, stack);
}

std::shared_ptr< const Module > CustomLibrary::build_module(const QString & name, QStringList & stack) const
{
    if (modules_.contains(name))
        return modules_.value(name);
    if (!defs_.contains(name))
        throw std::invalid_argument("unknown custom circuit " + name.toStdString());
    if (stack.contains(name) || stack.size() > max_depth)
        throw std::runtime_error("custom circuit " + name.toStdString() + " contains itself");
    stack.push_back(name);

    const QVariantMap def = defs_.value(name);

    //one Module port per bit: input ports = the INPUT nets inside (a bus INPUT: one per bit);
    //output ports = "__out_<label>" / "__out_<label>[i]", each driven by a buf
    const auto in_bits = port_bits(def, "inputs");
    const auto out_bits = port_bits(def, "outputs");
    std::vector< std::string > in_ports, out_ports;
    for (const auto & bit : in_bits)
        in_ports.push_back(bit.second.toStdString());
    for (const auto & bit : out_bits)
        out_ports.push_back("__out_" + bit.first.toStdString());

    auto m = std::make_shared< Module >(name.toStdString(), in_ports, out_ports);

    for (int i = 0; i < out_bits.size(); ++i)
        m->addGate(BuiltinGate::Type::BUF, { out_bits[i].second.toStdString() },
                   { out_ports[static_cast< std::size_t >(i)] });

    auto strings = [](const QVariant & v)
    {
        std::vector< std::string > r;
        for (const auto & s : v.toStringList())
            r.push_back(s.toStdString());
        return r;
    };

    for (const QVariant & v : def.value("netlist").toMap().value("gates").toList())
    {
        const QVariantMap g = v.toMap();
        const QString type = g.value("type").toString();
        const std::vector< std::string > ins = strings(g.value("inputs"));
        const std::vector< std::string > outs_ = strings(g.value("outputs"));
        ComponentWrapper p;
        read_params(g.value("params").toMap(), p);
        const std::string kind = component_kind(type);

        if (type == "CUSTOM")
        {
            const QString sub = g.value("params").toMap().value("name").toString();
            auto sub_module = build_module(sub, stack);
            const QVariantMap pins = g.value("pins").toMap();
            std::vector< std::string > sub_in, sub_out;
            for (const QString & port : input_ports(sub))
                sub_in.push_back(pins.value(port).toString().toStdString());    //"" = unconnected
            for (const QString & port : output_ports(sub))
                sub_out.push_back(pins.value(port).toString().toStdString());
            m->addInstance(sub_module, sub_in, sub_out);
        }
        else if (component::is_flipflop(kind))
            m->addFlipFlop(component::flipflop_type(kind), ins, outs_, "", component::flipflop_edge(p.falling));
        else if (type == "LATCH")
            m->addLatch(ins, outs_);
        else if (type == "ADDER")
        {
            const std::size_t size = p.size;
            m->addPrimitive([size](std::vector< Net * > i, std::vector< Net * > o, std::string n)
                            { return std::make_unique< Adder >(std::move(i), std::move(o), std::move(n), size); },
                            ins, outs_);
        }
        else if (type == "MUX")
        {
            const std::size_t w = p.width, b = p.bit_width;
            m->addPrimitive([w, b](std::vector< Net * > i, std::vector< Net * > o, std::string n)
                            { return std::make_unique< Mux >(std::move(i), std::move(o), std::move(n), w, b); },
                            ins, outs_);
        }
        else if (type == "SHIFTER")
        {
            const Shifter::Type t = component::shifter_type(p.op);
            const std::size_t size = p.size;
            m->addPrimitive([t, size](std::vector< Net * > i, std::vector< Net * > o, std::string n)
                            { return std::make_unique< Shifter >(t, std::move(i), std::move(o), std::move(n), size); },
                            ins, outs_);
        }
        else if (type == "REGISTER")
        {
            const std::size_t size = p.size;
            const Register::Edge e = component::register_edge(p.falling);
            m->addPrimitive([size, e](std::vector< Net * > i, std::vector< Net * > o, std::string n)
                            { return std::make_unique< Register >(std::move(i), std::move(o), std::move(n), size, e); },
                            ins, outs_);
        }
        else if (type == "CLOCK")
        {
            const std::uint64_t half = p.half_period;
            m->addPrimitive([half](std::vector< Net * >, std::vector< Net * > o, std::string n)
                            { return std::make_unique< Clock >(o.at(0), std::move(n), half); },
                            ins, outs_);
        }
        else
        {
            const auto t = BuiltinGate::typeFromName(type.toLower().toStdString());
            if (!t)
                throw std::invalid_argument("custom circuit " + name.toStdString() + ": unknown part " + type.toStdString());
            m->addGate(*t, ins, outs_);
        }
    }

    stack.removeLast();
    modules_.insert(name, m);
    return m;
}

//===========================================================================
// truth tables (submit)
//===========================================================================
bool CustomLibrary::tabled_parts_only(const QVariantMap & def, int depth) const
{
    if (depth > max_depth)
        return false;
    for (const QVariant & v : def.value("netlist").toMap().value("gates").toList())
    {
        const QVariantMap g = v.toMap();
        const QString type = g.value("type").toString();
        if (not_tabled.contains(type))
            return false;
        if (type == "CUSTOM")
        {
            const QString sub = g.value("params").toMap().value("name").toString();
            if (!defs_.contains(sub) || !tabled_parts_only(defs_.value(sub), depth + 1))
                return false;
        }
    }
    return true;
}

std::shared_ptr< const TruthTable > CustomLibrary::table(const QString & name) const
{
    const auto it = tables_.constFind(name);
    if (it != tables_.cend())
        return it.value();

    std::shared_ptr< const TruthTable > t;
    if (defs_.contains(name) && tabled_parts_only(defs_.value(name), 0)
            && static_cast< std::size_t >(input_ports(name).size()) <= kMaxTableInputs)
    {
        try
        {
            //from the expanded circuit: exactly what the simulator would otherwise run
            t = builder_.build(*module(name));
        }
        catch (const std::exception & e)
        {
            qWarning() << "[CustomLibrary::table]:" << name << e.what();
        }
    }
    tables_.insert(name, t);     //nullptr too: the next submit does not try again
    return t;
}

//===========================================================================
// preview flattening
//===========================================================================
bool CustomLibrary::flatten(const QVariantMap & entry, const std::string & prefix,
                            std::vector< LazyGate > & out, std::vector< std::string > & nets) const
{
    const QString name = entry.value("params").toMap().value("name").toString();
    if (!defs_.contains(name))
    {
        qWarning() << "[CustomLibrary::flatten]: unknown custom circuit" << name;
        return false;
    }
    //outer nets of the top-level part are used as they are
    auto outer = [](const QString & n) { return n.toStdString(); };
    return flatten_def(defs_.value(name), entry.value("pins").toMap(), outer, prefix, out, nets, 0);
}

bool CustomLibrary::flatten_def(const QVariantMap & def, const QVariantMap & pins,
                                const std::function< std::string(const QString &) > & outer,
                                const std::string & prefix, std::vector< LazyGate > & out,
                                std::vector< std::string > & nets, int depth) const
{
    if (depth > max_depth)
    {
        qWarning() << "[CustomLibrary::flatten]: circuits nested too deep at" << QString::fromStdString(prefix);
        return false;
    }

    //inner input-port nets are the outer nets bound to those ports (unbound: a private, undriven net)
    QMap< QString, std::string > port_net;
    for (const auto & bit : port_bits(def, "inputs"))
    {
        const QString bound = pins.value(bit.first).toString();
        if (!bound.isEmpty())
            port_net.insert(bit.second, outer(bound));
    }
    auto inner = [&](const QString & n) -> std::string
    {
        if (port_net.contains(n))
            return port_net.value(n);
        return prefix + "." + n.toStdString();
    };

    for (const QVariant & n : def.value("netlist").toMap().value("nets").toList())
        if (!port_net.contains(n.toString()))
            nets.push_back(inner(n.toString()));

    //output ports: buf from the watched inner net to the outer net (mirrors the Module)
    for (const auto & bit : port_bits(def, "outputs"))
    {
        const QString bound = pins.value(bit.first).toString();
        if (bound.isEmpty())
            continue;
        LazyGate buf;
        buf.kind = "buf";
        buf.inputs = { inner(bit.second) };
        buf.outputs = { outer(bound) };
        out.push_back(buf);
    }

    int k = 0;
    for (const QVariant & v : def.value("netlist").toMap().value("gates").toList())
    {
        const QVariantMap g = v.toMap();
        if (g.value("type").toString() == "CUSTOM")
        {
            const QString sub = g.value("params").toMap().value("name").toString();
            if (!defs_.contains(sub))
            {
                qWarning() << "[CustomLibrary::flatten]: unknown custom circuit" << sub;
                return false;
            }
            if (!flatten_def(defs_.value(sub), g.value("pins").toMap(), inner,
                             prefix + "." + sub.toStdString() + std::to_string(k++), out, nets, depth + 1))
                return false;
        }
        else
            out.push_back(lazy_gate(g, inner));
    }
    return true;
}
