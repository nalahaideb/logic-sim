/**
 * @file keybutton.cpp
 * @brief KeyButton: keycap button.
 */

#include "keybutton.h"

#include <QFontMetricsF>
#include <QPainter>
#include <QVariantAnimation>
#include <QtMath>
#include <algorithm>

namespace
{
    constexpr qreal MARGIN = 2.0;      ///< room around the key for anti-aliasing and pixel snapping
    constexpr qreal REBOUND = 0.15;    ///< the most the key rises above rest when it springs back (x travel)
    constexpr qreal PAD = 6.0;         ///< least room between the legend and the edges of the top face
    constexpr int LEGEND_MIN_PX = 11;  ///< readability floor for the legend

    /// convex hull (monotone chain)
    QPolygonF hull(QList< QPointF > pts)
    {
        std::sort(pts.begin(), pts.end(), [](const QPointF & a, const QPointF & b) {
            return a.x() < b.x() || (a.x() == b.x() && a.y() < b.y());
        });
        auto turn = [](const QPointF & o, const QPointF & a, const QPointF & b) {
            return (a.x() - o.x()) * (b.y() - o.y()) - (a.y() - o.y()) * (b.x() - o.x());
        };
        QPolygonF h(2 * pts.size());
        int k = 0;
        for (const QPointF & p : pts)
        {
            while (k >= 2 && turn(h[k - 2], h[k - 1], p) <= 0)
                --k;
            h[k++] = p;
        }
        for (int i = int(pts.size()) - 2, lower = k + 1; i >= 0; --i)
        {
            while (k >= lower && turn(h[k - 2], h[k - 1], pts[i]) <= 0)
                --k;
            h[k++] = pts[i];
        }
        h.resize(k - 1);
        return h;
    }
}

KeyButton::KeyButton(QWidget * parent) : QPushButton(parent)
{
    init();
}

KeyButton::KeyButton(const QString & text, QWidget * parent) : QPushButton(text, parent)
{
    init();
}

void KeyButton::init()
{
    setAutoFillBackground(false);

    anim = new QVariantAnimation(this);
    connect(anim, &QVariantAnimation::valueChanged, this, [this](const QVariant & v) {
        level = v.toReal();
        update();
    });
    connect(this, &QAbstractButton::pressed, this,
            [this] { sink_to(1.0, look_.press_ms, QEasingCurve::OutQuad); });
    connect(this, &QAbstractButton::released, this,
            [this] { sink_to(isChecked() ? 1.0 : 0.0, look_.release_ms, QEasingCurve::OutBack); });
    connect(this, &QAbstractButton::toggled, this, [this](bool on) {
        if (!isDown())
            sink_to(on ? 1.0 : 0.0, look_.release_ms, QEasingCurve::OutBack);
    });
}

void KeyButton::set_look(const KeyLook & look)
{
    look_ = look;
    updateGeometry();
    update();
}

void KeyButton::sink_to(qreal target, int ms, QEasingCurve::Type easing)
{
    anim->stop();
    anim->setStartValue(level);
    anim->setEndValue(target);
    anim->setDuration(ms);
    anim->setEasingCurve(easing);
    anim->start();
}

QFont KeyButton::legend_font(int px) const
{
    QFont f = font();
    f.setBold(true);
    f.setPixelSize(px);
    f.setLetterSpacing(QFont::AbsoluteSpacing, look_.letter_spacing);
    return f;
}

/// from the top face at rest to where it would meet the panel, in whole pixels (sharp edges)
QPointF KeyButton::panel_offset() const
{
    const qreal a = qDegreesToRadians(look_.side_angle);
    return QPointF(qCos(a) * look_.height, qSin(a) * look_.height).toPoint();
}

/// how far the socket reaches past the top face (at its highest) on each side
QMarginsF KeyButton::reach() const
{
    const qreal h = look_.height;
    const QPointF d = h > 0.0 ? panel_offset() * ((h + REBOUND * look_.travel) / h) : QPointF();
    const qreal k = look_.taper + look_.socket;
    return {qMax(0.0, k - d.x()), qMax(0.0, k - d.y()), qMax(0.0, k + d.x()), qMax(0.0, k + d.y())};
}

/// the top face when it stands z above the panel (the key fills the widget)
QRectF KeyButton::face_at(qreal z) const
{
    const qreal h = look_.height;
    const QPointF per_px = h > 0.0 ? panel_offset() / h : QPointF();
    const QRectF highest = QRectF(rect()).marginsRemoved(reach() + QMarginsF(MARGIN, MARGIN, MARGIN, MARGIN));
    const QRectF rest = highest.translated(per_px * (REBOUND * look_.travel));
    // on whole pixels, so 1 px edges are sharp at rest
    const QRectF snapped(qFloor(rest.x()) + 0.5, qFloor(rest.y()) + 0.5, qFloor(rest.width()),
                         qFloor(rest.height()));
    return snapped.translated(per_px * (h - z));
}

/// widget size whose top face holds the legend with this much room around it
QSize KeyButton::size_for(const QFontMetricsF & fm, qreal pad_x, qreal pad_y) const
{
    const QMarginsF r = reach();
    return {qCeil(fm.horizontalAdvance(text().toUpper()) + 2.0 * pad_x + r.left() + r.right() + 2.0 * MARGIN) + 1,
            qCeil(fm.height() + 2.0 * pad_y + r.top() + r.bottom() + 2.0 * MARGIN) + 1};
}

QSize KeyButton::sizeHint() const
{
    const QSize s = size_for(QFontMetricsF(legend_font(look_.font_px)), look_.font_px, 9.0);
    return {qMax(s.width(), 110), s.height()};
}

QSize KeyButton::minimumSizeHint() const
{
    return size_for(QFontMetricsF(legend_font(LEGEND_MIN_PX)), PAD, 2.0);
}

void KeyButton::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);

    const qreal t = look_.taper, e = look_.socket;
    const QRectF face = face_at(look_.height - look_.travel * qBound(-REBOUND, level, 1.0));
    const QRectF base = face_at(0.0).adjusted(-t, -t, t, t);

    // 1. the hole in the panel the key sinks into
    p.setPen(Qt::NoPen);
    p.setBrush(palette().color(QPalette::Window).darker(160));
    p.drawRect(base.adjusted(-e, -e, e, e));

    if (!isEnabled())
        p.setOpacity(0.5);

    // 2. body: the silhouette in the bottom side's colour, then the left (or right) side over it
    const QPolygonF body = hull({face.topLeft(), face.topRight(), face.bottomRight(), face.bottomLeft(),
                                 base.topLeft(), base.topRight(), base.bottomRight(), base.bottomLeft()});
    p.setBrush(look_.bottom);
    p.drawPolygon(body);
    const bool left = panel_offset().x() <= 0.0;
    p.setBrush(look_.side);
    p.drawPolygon(left ? QPolygonF{face.topLeft(), face.bottomLeft(), base.bottomLeft(), base.topLeft()}
                       : QPolygonF{face.topRight(), face.bottomRight(), base.bottomRight(), base.topRight()});

    // 3. top face, lit from the top-left
    QLinearGradient light(face.topLeft(), face.bottomRight());
    light.setColorAt(0.0, look_.top_light);
    light.setColorAt(1.0, look_.top);
    p.setBrush(light);
    p.drawRect(face);

    // 4. legend (shrinks to fit, then elides)
    {
        const QString label = text().toUpper();
        const qreal room = face.width() - 2.0 * PAD;
        int px = look_.font_px;
        QFont lf = legend_font(px);
        auto too_big = [&] {
            const QFontMetricsF fm(lf);
            return fm.horizontalAdvance(label) > room || fm.height() > face.height() - 4.0;
        };
        while (px > LEGEND_MIN_PX && too_big())
            lf = legend_font(--px);
        p.setFont(lf);
        p.setPen(look_.legend);
        p.drawText(face, Qt::AlignCenter, QFontMetricsF(lf).elidedText(label, Qt::ElideRight, room));
    }

    // 5. edges: light catching the top-left rim, creases where the face meets the sides, outline
    p.setBrush(Qt::NoBrush);
    p.setPen(QPen(QColor(255, 255, 255, 190), 1.0));
    const QRectF rim = face.adjusted(1, 1, -1, -1);
    p.drawPolyline(QPolygonF{rim.bottomLeft(), rim.topLeft(), rim.topRight()});
    QColor crease = look_.edge;
    crease.setAlphaF(crease.alphaF() * 0.4);
    p.setPen(QPen(crease, 1.0));
    p.drawRect(face);
    p.drawLine(left ? face.bottomLeft() : face.bottomRight(), left ? base.bottomLeft() : base.bottomRight());
    p.setPen(QPen(look_.edge, 1.0));
    p.drawPolygon(body);

    // 6. keyboard focus (not after a click): a ring just inside the top face
    if (hasFocus() && window()->testAttribute(Qt::WA_KeyboardFocusChange))
    {
        p.setPen(QPen(palette().color(QPalette::Highlight), 1.5));
        p.drawRect(face.adjusted(2.5, 2.5, -2.5, -2.5));
    }
}
