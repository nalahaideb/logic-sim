/**
 * @file keybutton.h
 * @brief A push button drawn as an ivory keycap seen from slightly above.
 */

#ifndef KEYBUTTON_H
#define KEYBUTTON_H

#include <QColor>
#include <QEasingCurve>
#include <QPushButton>

class QVariantAnimation;

/**
 * @struct KeyLook
 * @brief Every number and colour of a KeyButton's look, in one place.
 *
 * The key's top face is drawn flat and upright (edges parallel to the window);
 * its sides run from the face back to the panel in the direction side_angle.
 * Lengths are pixels.
 */
struct KeyLook
{
    qreal side_angle = 120.0;  ///< direction of the sides, degrees clockwise from "right":
                               ///< 90 = straight down, more = down-left, less = down-right
    qreal height = 10.0;       ///< how far the key stands out of the panel at rest
    qreal travel = 7.0;        ///< how far the key sinks when pressed
    qreal taper = 3.0;         ///< base larger than the top face on every side (the keycap slope)
    qreal socket = 2.0;        ///< the hole in the panel is this much larger than the base, every side

    int font_px = 14;            ///< legend size; shrinks to fit a small key, never below 11
    qreal letter_spacing = 1.0;  ///< extra space between legend letters

    QColor top_light{0xF8, 0xF2, 0xE2};  ///< top face, top-left corner (ivory)
    QColor top{0xEC, 0xE3, 0xCC};        ///< top face, bottom-right corner
    QColor side{0xD9, 0xCE, 0xB3};       ///< the left (or right) side
    QColor bottom{0xBF, 0xB2, 0x94};     ///< the side below the face
    QColor edge{0x2B, 0x25, 0x19, 210};  ///< outline
    QColor legend{0x14, 0x12, 0x10};     ///< label ink

    int press_ms = 45;      ///< sink duration
    int release_ms = 150;   ///< spring-back duration (overshoots slightly, like a real key)
};

/**
 * @class KeyButton
 * @brief QPushButton painted as a keycap with its label printed on the top face.
 *
 * Drop-in replacement for QPushButton (promote it in Designer). The key fills
 * the widget. Press sinks the key toward the panel; release springs it back.
 */
class KeyButton : public QPushButton
{
    Q_OBJECT

public:
    explicit KeyButton(QWidget * parent = nullptr);
    explicit KeyButton(const QString & text, QWidget * parent = nullptr);

    QSize sizeHint() const override;
    QSize minimumSizeHint() const override;

    const KeyLook & look() const { return look_; }
    void set_look(const KeyLook & look);

protected:
    void paintEvent(QPaintEvent * event) override;

private:
    void init();
    QPointF panel_offset() const;
    QMarginsF reach() const;
    QRectF face_at(qreal z) const;
    QFont legend_font(int px) const;
    QSize size_for(const QFontMetricsF & fm, qreal pad_x, qreal pad_y) const;
    void sink_to(qreal target, int ms, QEasingCurve::Type easing);

    KeyLook look_;
    qreal level = 0.0;                    ///< 0 = up, 1 = fully pressed (dips below 0 on the rebound)
    QVariantAnimation * anim = nullptr;
};

#endif // KEYBUTTON_H
