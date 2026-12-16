/**
 * @file faceplate.cpp
 * @brief The start menu's faceplate: molded plastic, engraved titles, the logo nameplate.
 */

#include "faceplate.h"

#include <QPainter>
#include <QtMath>

namespace
{
    // the Sandbox's lettering (Theme.qml: metalEdge, panelTextStrong, metalShine)
    const QColor EDGE(0x2a, 0x2e, 0x34);
    const QColor INK(0x15, 0x18, 0x1c);
    const QColor SHINE(255, 255, 255, 0xb0);
    const QColor SHADOW(0, 0, 0, 0x50);

    constexpr qreal GRAIN = 0.08;       ///< opacity of the strongest speck (Theme.plasticGrainStrength)
    constexpr int TILE = 256;           ///< the plastic tile's size
    constexpr qreal PLATE_SHADOW = 3;   ///< how far the nameplate's shadow falls below it

    /// Bold capitals, spaced out a little: the lettering of titles and the nameplate.
    QFont capitals(QFont f, qreal spacing)
    {
        f.setBold(true);
        f.setCapitalization(QFont::AllUppercase);
        f.setLetterSpacing(QFont::PercentageSpacing, spacing);
        return f;
    }

    /// A steel screw head with a slot, centered on @p c.
    void screw(QPainter & p, QPointF c, qreal r)
    {
        QRadialGradient head(c - QPointF(r * 0.35, r * 0.35), r * 1.4);
        head.setColorAt(0.0, QColor(0xf0, 0xf2, 0xf4));
        head.setColorAt(1.0, QColor(0x7a, 0x80, 0x88));
        p.setBrush(head);
        p.setPen(QPen(QColor(0x0b, 0x0c, 0x0e), 1));
        p.drawEllipse(c, r, r);
        const QPointF slot(r * 0.62, -r * 0.36);   // turned about 30 degrees
        p.setPen(QPen(EDGE, qMax(1.0, r * 0.28), Qt::SolidLine, Qt::RoundCap));
        p.drawLine(c - slot, c + slot);
    }
}

QPixmap faceplate::molded_plastic()
{
    // fine specks, light and dark: the same recipe as surfaces.js plasticPattern()
    static const QPixmap tile = [] {
        QImage img(TILE, TILE, QImage::Format_RGB32);
        img.fill(PLASTIC);
        QPainter p(&img);
        quint32 s = 1;
        auto random = [&s] {
            s = s * 1664525u + 1013904223u;
            return s / 4294967296.0;
        };
        for (int k = TILE * TILE / 6; k > 0; --k)
        {
            const int x = int(random() * TILE), y = int(random() * TILE);
            QColor speck = random() < 0.5 ? QColor(Qt::white) : QColor(Qt::black);
            speck.setAlphaF(GRAIN * random());
            p.fillRect(QRect(x, y, 1, 1), speck);
        }
        return QPixmap::fromImage(img);
    }();
    return tile;
}

void faceplate::apply(QWidget * window)
{
    QPalette p = window->palette();
    p.setBrush(QPalette::Window, QBrush(PLASTIC, molded_plastic()));
    p.setColor(QPalette::WindowText, INK);
    p.setColor(QPalette::ButtonText, INK);
    window->setPalette(p);
}

// ---------------------------------------------------------------------------------------- EngravedLabel

QFont EngravedLabel::lettering() const
{
    return capitals(font(), 106);
}

QSize EngravedLabel::sizeHint() const
{
    const QFontMetrics fm(lettering());
    const int m = 2 * margin() + 2;
    return { fm.horizontalAdvance(text()) + m, fm.height() + m };
}

void EngravedLabel::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    p.setRenderHint(QPainter::TextAntialiasing);
    p.setFont(lettering());
    const QRect r = contentsRect().adjusted(margin(), margin(), -margin(), -margin());
    const int flags = int(alignment());
    // the cut's lower edge catches the light, its upper edge is in shadow, its floor is dark
    p.setPen(SHINE);
    p.drawText(r.translated(0, 1), flags, text());
    p.setPen(SHADOW);
    p.drawText(r.translated(0, -1), flags, text());
    p.setPen(INK);
    p.drawText(r, flags, text());
}

// -------------------------------------------------------------------------------------------- Nameplate

QFont Nameplate::lettering() const
{
    QFont f = capitals(font(), 112);
    f.setCapitalization(QFont::MixedCase);     // as typed: "LOGI-SYN v0.1" keeps its small v
    return f;
}

QSize Nameplate::sizeHint() const
{
    const QFontMetricsF fm(lettering());
    const qreal end = fm.height() * 0.9;   // each end: a screw and some room
    return { qCeil(fm.horizontalAdvance(text()) + 2 * end), qCeil(fm.height() * 1.5 + PLATE_SHADOW) };
}

void Nameplate::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    const QFont f = lettering();
    const QFontMetricsF fm(f);
    const QRectF plate = QRectF(rect()).adjusted(0.5, 0.5, -0.5, -0.5 - PLATE_SHADOW);
    const qreal radius = plate.height() * 0.12;

    // its shadow on the faceplate
    p.setPen(Qt::NoPen);
    p.setBrush(QColor(0, 0, 0, 70));
    p.drawRoundedRect(plate.translated(0, PLATE_SHADOW), radius, radius);

    // dark plastic, glossier toward the top, light along its top edge
    QLinearGradient plastic(plate.topLeft(), plate.bottomLeft());
    plastic.setColorAt(0.0, QColor(0x3a, 0x3e, 0x44));
    plastic.setColorAt(0.45, QColor(0x22, 0x25, 0x29));
    plastic.setColorAt(1.0, QColor(0x18, 0x1a, 0x1d));
    p.setBrush(plastic);
    p.setPen(QPen(QColor(0x0b, 0x0c, 0x0e), 1));
    p.drawRoundedRect(plate, radius, radius);
    p.setPen(QPen(QColor(255, 255, 255, 45), 1));
    p.drawLine(QPointF(plate.left() + radius, plate.top() + 1.5), QPointF(plate.right() - radius, plate.top() + 1.5));

    // a screw at each end
    const qreal end = fm.height() * 0.9;
    for (qreal x : { plate.left() + end / 2, plate.right() - end / 2 })
        screw(p, QPointF(x, plate.center().y()), plate.height() * 0.13);

    // the lettering, inlaid in silver: the recess's top edge in shadow, its bottom edge lit
    const QRectF letters = plate.adjusted(end, 0, -end, 0);
    p.setFont(f);
    p.setPen(QColor(0, 0, 0, 220));
    p.drawText(letters.translated(0, -1), Qt::AlignCenter, text());
    p.setPen(QColor(255, 255, 255, 60));
    p.drawText(letters.translated(0, 1.2), Qt::AlignCenter, text());
    const qreal mid = letters.center().y(), cap = fm.capHeight() / 2;
    QLinearGradient silver(0, mid - cap, 0, mid + cap);
    silver.setColorAt(0.0, QColor(0xf4, 0xf6, 0xf8));
    silver.setColorAt(0.5, QColor(0xb4, 0xba, 0xc2));
    silver.setColorAt(1.0, QColor(0xe2, 0xe6, 0xea));
    p.setPen(QPen(QBrush(silver), 1));
    p.drawText(letters, Qt::AlignCenter, text());
}
