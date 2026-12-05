/**
 * @file glassbutton.cpp
 * @brief GlassButton: glassy capsule button.
 */

#include "glassbutton.h"

#include <QEnterEvent>
#include <QPainter>
#include <QPainterPath>
#include <QVariantAnimation>
#include <QtMath>

namespace
{
    /// linear blend between two colours (t in [0,1]), alpha included
    QColor mix(const QColor & a, const QColor & b, qreal t)
    {
        return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t,
                                a.greenF() + (b.greenF() - a.greenF()) * t,
                                a.blueF() + (b.blueF() - a.blueF()) * t,
                                a.alphaF() + (b.alphaF() - a.alphaF()) * t);
    }

    QColor grey_of(const QColor & c)
    {
        int g = qGray(c.rgb());
        return QColor(g, g, g, c.alpha());
    }

    /// capsule (fully rounded ends) path inside r
    QPainterPath capsule(const QRectF & r)
    {
        QPainterPath p;
        qreal rad = r.height() / 2.0;
        p.addRoundedRect(r, rad, rad);
        return p;
    }

    constexpr int GLOW_MARGIN = 3;  ///< room around the capsule for the hover/focus halo
}

GlassButton::GlassButton(QWidget * parent) : QPushButton(parent)
{
    init();
}

GlassButton::GlassButton(const QString & text, QWidget * parent) : QPushButton(text, parent)
{
    init();
}

void GlassButton::init()
{
    setAttribute(Qt::WA_Hover);
    setAutoFillBackground(false);

    QFont f = font();
    f.setWeight(QFont::DemiBold);
    f.setPointSizeF(f.pointSizeF() * 1.1);
    setFont(f);

    hover_anim = new QVariantAnimation(this);
    hover_anim->setDuration(180);
    hover_anim->setEasingCurve(QEasingCurve::OutCubic);
    connect(hover_anim, &QVariantAnimation::valueChanged, this, [this](const QVariant & v) {
        hover_level = v.toReal();
        update();
    });
}

QSize GlassButton::sizeHint() const
{
    QFontMetrics fm(font());
    int h = qMax(38, fm.height() + 18) + 2 * GLOW_MARGIN;
    int w = fm.horizontalAdvance(text()) + h + 24;  // text + both rounded ends + padding
    return {qMax(w, 110), h};
}

QSize GlassButton::minimumSizeHint() const
{
    QFontMetrics fm(font());
    int h = fm.height() + 12 + 2 * GLOW_MARGIN;
    return {fm.horizontalAdvance(text()) + h, h};
}

void GlassButton::enterEvent(QEnterEvent * event)
{
    animate_hover_to(1.0);
    QPushButton::enterEvent(event);
}

void GlassButton::leaveEvent(QEvent * event)
{
    animate_hover_to(0.0);
    QPushButton::leaveEvent(event);
}

void GlassButton::animate_hover_to(qreal target)
{
    hover_anim->stop();
    hover_anim->setStartValue(hover_level);
    hover_anim->setEndValue(target);
    hover_anim->start();
}

void GlassButton::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);

    const bool enabled = isEnabled();
    const bool pressed = isDown() || isChecked();
    const qreal hv = enabled ? hover_level : 0.0;

    // all colors go through this so a disabled button reads as frosted grey glass
    auto c = [enabled](QColor col) { return enabled ? col : grey_of(col); };

    const QRectF outer = QRectF(rect()).adjusted(GLOW_MARGIN, GLOW_MARGIN, -GLOW_MARGIN, -GLOW_MARGIN);
    const qreal w = outer.width();
    const qreal h = outer.height();
    const QPainterPath body = capsule(outer.adjusted(0.5, 0.5, -0.5, -0.5));

    // --- 0. outer halo (hover / keyboard focus) ---------------------------------------
    qreal halo = qMax(hv, hasFocus() ? 0.55 : 0.0);
    if (halo > 0.0)
    {
        for (int i = GLOW_MARGIN; i >= 1; --i)
        {
            QColor g = c(QColor(90, 200, 255));
            g.setAlphaF(0.22 * halo * (1.0 - (i - 1) / qreal(GLOW_MARGIN)));
            p.setPen(QPen(g, 2.0));
            p.setBrush(Qt::NoBrush);
            p.drawPath(capsule(outer.adjusted(-i + 1, -i + 1, i - 1, i - 1)));
        }
    }

    // --- 1. body: deep blue glass, lighter toward the upper middle --------------------
    {
        QLinearGradient base(outer.topLeft(), outer.bottomLeft());
        QColor top = pressed ? QColor(22, 62, 112) : mix(QColor(38, 92, 156), QColor(52, 116, 186), hv);
        QColor mid = pressed ? QColor(10, 38, 78) : mix(QColor(16, 56, 108), QColor(22, 72, 134), hv);
        QColor bot = pressed ? QColor(6, 26, 56) : QColor(8, 34, 72);
        base.setColorAt(0.0, c(top));
        base.setColorAt(0.5, c(mid));
        base.setColorAt(1.0, c(bot));
        p.fillPath(body, base);
    }

    p.save();
    p.setClipPath(body);

    // --- 2. cyan glow welling up from the bottom centre (the "marble" core) -----------
    {
        p.save();
        p.translate(outer.center().x(), outer.bottom() + h * 0.12);
        p.scale(w * 0.62, h * 0.85);
        QRadialGradient glow(QPointF(0, 0), 1.0);
        qreal strength = pressed ? 0.5 : 0.9 + 0.1 * hv;
        QColor core = c(mix(QColor(85, 205, 255), QColor(150, 240, 255), hv));
        QColor edge = core;
        core.setAlphaF(strength);
        edge.setAlphaF(0.0);
        glow.setColorAt(0.0, core);
        glow.setColorAt(0.55, QColor(edge.red(), edge.green(), edge.blue(), int(255 * strength * 0.35)));
        glow.setColorAt(1.0, edge);
        p.fillRect(QRectF(-1, -1, 2, 2), glow);
        p.restore();
    }

    // --- 3. darker shading at the ends so it reads as a rounded solid -----------------
    {
        QLinearGradient sides(outer.topLeft(), outer.topRight());
        QColor shade = c(QColor(0, 12, 32));
        QColor clear = shade;
        shade.setAlphaF(0.45);
        clear.setAlphaF(0.0);
        sides.setColorAt(0.0, shade);
        sides.setColorAt(qMin(0.5, h * 0.5 / w), clear);
        sides.setColorAt(qMax(0.5, 1.0 - h * 0.5 / w), clear);
        sides.setColorAt(1.0, shade);
        p.fillRect(outer, sides);
    }

    // --- 4. gloss cap over the top half -----------------------------------------------
    {
        QRectF cap(outer.left() + h * 0.18, outer.top() + 1.5,
                   w - h * 0.36, h * 0.48);
        QLinearGradient gloss(cap.topLeft(), cap.bottomLeft());
        qreal a = pressed ? 0.35 : 0.62 + 0.12 * hv;
        gloss.setColorAt(0.0, QColor(255, 255, 255, int(255 * a)));
        gloss.setColorAt(0.85, QColor(255, 255, 255, int(255 * a * 0.18)));
        gloss.setColorAt(1.0, QColor(255, 255, 255, int(255 * a * 0.08)));
        p.fillPath(capsule(cap), gloss);
    }

    p.restore(); // drop clip

    // --- 5. edges: thin light inner rim + dark outer rim ------------------------------
    {
        QLinearGradient inner(outer.topLeft(), outer.bottomLeft());
        inner.setColorAt(0.0, QColor(255, 255, 255, pressed ? 50 : 130));
        inner.setColorAt(0.5, QColor(255, 255, 255, 25));
        inner.setColorAt(1.0, c(QColor(140, 225, 255, int(90 + 80 * hv))));
        p.setBrush(Qt::NoBrush);
        p.setPen(QPen(QBrush(inner), 1.0));
        p.drawPath(capsule(outer.adjusted(1.5, 1.5, -1.5, -1.5)));

        p.setPen(QPen(c(QColor(4, 20, 46, 230)), 1.0));
        p.drawPath(body);
    }

    // --- 6. label ---------------------------------------------------------------------
    {
        QRectF tr = outer;
        if (pressed)
            tr.translate(0, 1);
        p.setFont(font());
        p.setPen(QColor(0, 14, 36, enabled ? 170 : 90));
        p.drawText(tr.translated(0, 1), Qt::AlignCenter, text());
        p.setPen(enabled ? QColor(255, 255, 255) : QColor(200, 205, 210));
        p.drawText(tr, Qt::AlignCenter, text());
    }
}
