#include "sandboxwindow.h"

SandboxWindow::SandboxWindow(QObject * parent) : QObject(parent) {}

void SandboxWindow::show_window()
{
    if (!m_window)
    {
        //initiate drawing surface
        m_engine.loadFromModule("logic_sim", "Sandbox");

        if (m_engine.rootObjects().isEmpty()) {
            qWarning("Failed to load Sandbox.qml");
            return;
        }

        m_window = qobject_cast<QQuickWindow *>(m_engine.rootObjects().constLast());
        if (!m_window) {
            qWarning("Sandbox.qml root must be a Window or ApplicationWindow");
            return;
        }

        QQmlApplicationEngine::connect(m_window, SIGNAL(submitted(QString)),
                                       this, SIGNAL(textSubmitted(QString)));
     }

    //only call if minimized
    if (m_window->windowStates() & Qt::WindowMinimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}
