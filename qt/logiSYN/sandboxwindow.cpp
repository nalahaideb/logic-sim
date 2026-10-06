#include "sandboxwindow.h"

SandboxWindow::SandboxWindow(QObject * parent) {}

void SandboxWindow::show_window()
{
    if (!m_window)
    {
        // First request: create the QML window (Qt 6.5+)
        m_engine.loadFromModule("logiSYN", "QmlWindow");

        if (m_engine.rootObjects().isEmpty()) {
            qWarning("Failed to load QmlWindow.qml");
            return;
        }

        m_window = qobject_cast<QQuickWindow *>(m_engine.rootObjects().constLast());
        if (!m_window) {
            qWarning("QmlWindow.qml root must be a Window or ApplicationWindow");
            return;
        }

        // Hook up a QML signal to a C++ signal
    //     QQmlApplicationEngine::connect(m_window, SIGNAL(submitted(QString)),
    //                                    this, SIGNAL(textSubmitted(QString)));
     }

    // Already exists (possibly hidden or minimized): bring it to the front
    if (m_window->windowStates() & Qt::WindowMinimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}
