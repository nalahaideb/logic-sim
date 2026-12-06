// Runs every tests/qml/tst_*.qml (Qt Quick Test). The logic_sim module is a static
// library, so its QML plugin is imported here and `import logic_sim` just works.
//
// Also provides `snapshots` to the QML tests: pixel snapshots of an item, compared with the
// baselines in tests/qml/snapshots/ (see tst_look.qml). LOGISYN_UPDATE_SNAPSHOTS=1 rewrites them.
#include <QBuffer>
#include <QCoreApplication>
#include <QDir>
#include <QImage>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtQml/qqmlextensionplugin.h>
#include <QtQuickTest/quicktest.h>

Q_IMPORT_QML_PLUGIN(logic_simPlugin)

class Snapshots : public QObject
{
    Q_OBJECT
public:
    /// Compares what @p item shows on screen with snapshots/<name>.png.
    /// @return "" if identical (or the baseline was just written), else what differs.
    Q_INVOKABLE QString check(QQuickItem * item, const QString & name)
    {
        if (!item || !item->window())
            return "no item / window";
        const QImage full = item->window()->grabWindow();
        const qreal dpr = full.devicePixelRatio();
        const QRect r = item->mapRectToScene(QRectF(0, 0, item->width(), item->height())).toAlignedRect();
        // through PNG and back, like the baseline: semi-transparent pixels then compare exactly
        QByteArray png;
        QBuffer buffer(&png);
        full.copy(QRect(r.topLeft() * dpr, r.size() * dpr)).save(&buffer, "PNG");
        const QImage got = QImage::fromData(png, "PNG").convertToFormat(QImage::Format_ARGB32);

        const QString base = QStringLiteral(QUICK_TEST_SOURCE_DIR "/snapshots/") + name + ".png";
        if (qEnvironmentVariableIsSet("LOGISYN_UPDATE_SNAPSHOTS"))
        {
            QDir().mkpath(QFileInfo(base).absolutePath());
            got.save(base);
            return {};
        }
        const QImage want = QImage(base).convertToFormat(QImage::Format_ARGB32);
        if (want.isNull())
            return "no baseline " + base + " (run with LOGISYN_UPDATE_SNAPSHOTS=1 to create it)";

        QString problem;
        if (want.size() != got.size())
            problem = QStringLiteral("size %1x%2, baseline %3x%4")
                          .arg(got.width()).arg(got.height()).arg(want.width()).arg(want.height());
        else
        {
            int diff = 0;
            for (int y = 0; y < got.height(); ++y)
                for (int x = 0; x < got.width(); ++x)
                    diff += got.pixel(x, y) != want.pixel(x, y);
            if (diff > 0)
                problem = QString::number(diff) + " pixels differ";
        }
        if (!problem.isEmpty())
        {
            const QString out = QCoreApplication::applicationDirPath() + "/snapshot-failures/" + name + ".png";
            QDir().mkpath(QFileInfo(out).absolutePath());
            got.save(out);
            problem += " (actual image: " + out + ")";
        }
        return problem;
    }
};

class Setup : public QObject
{
    Q_OBJECT
public slots:
    void qmlEngineAvailable(QQmlEngine * engine)
    {
        engine->rootContext()->setContextProperty("snapshots", &snapshots);
    }

private:
    Snapshots snapshots;
};

QUICK_TEST_MAIN_WITH_SETUP(logisyn_qml, Setup)

#include "tst_qml.moc"
