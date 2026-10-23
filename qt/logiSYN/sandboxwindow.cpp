#include "sandboxwindow.h"

SandboxWindow::SandboxWindow(QObject * parent) : QObject(parent)
{
}

void SandboxWindow::show_window()
{
    if (!m_window)
    {
        //initiate drawing surface
        m_engine.loadFromModule("logic_sim", "Sandbox");

        if (m_engine.rootObjects().isEmpty())
        {
            qWarning("Failed to load Sandbox.qml");
            return;
        }

        m_window = qobject_cast<QQuickWindow *>(m_engine.rootObjects().constLast());
        if (!m_window)
        {
            qWarning("Sandbox.qml root must be a Window or ApplicationWindow");
            return;
        }
        //set up connection for submit button in QML canvas
        QObject::connect(m_window, SIGNAL(user_submit(QVariant, QVariant, QVariant)),
                          this, SLOT(submit_received(QVariant, QVariant, QVariant)));
    }
    //only call if minimized
    if (m_window->windowStates() & Qt::WindowMinimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}

//debug for now, correctly receives gate/net/input info
void SandboxWindow::submit_received(const QVariant & nets, const QVariant & gates, const QVariant & inputs)
{
    qWarning() << "nets:" << nets.toStringList();
    for (const QVariant &v : inputs.toList())
    {
        QVariantMap m = v.toMap();
        qWarning() << "input" << m["name"].toString() << "net" << m["net"].toString()
                   << "value" << m["value"].toBool();
    }
    for (const QVariant &v : gates.toList())
    {
        QVariantMap m = v.toMap();
        qWarning() << "gate" << m["type"].toString()
                   << "in" << m["inputs"].toStringList() << "out" << m["outputs"].toStringList();
    }
}

BuiltinGate::Type get_type(const std::string s)
{
    if (s == "AND")
        return BuiltinGate::Type::AND;
    else if (s == "OR")
        return BuiltinGate::Type::OR;
    else if (s == "XOR")
        return BuiltinGate::Type::XOR;
    else if (s == "NAND")
        return BuiltinGate::Type::NAND;
    else
        throw -1;
}

