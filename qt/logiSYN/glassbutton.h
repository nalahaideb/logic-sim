/**
 * @file glassbutton.h
 * @brief A Windows 7 "start orb" style push button: a blue glass marble capsule.
 */

#ifndef GLASSBUTTON_H
#define GLASSBUTTON_H

#include <QPushButton>

class QVariantAnimation;

/**
 * @class GlassButton
 * @brief QPushButton painted as a glossy, blue-tinted glass capsule.
 *
 * Drop-in replacement for QPushButton (promote it in Designer). Painting is
 * layered like the Win7 start orb:
 *   1. dark navy rim,
 *   2. deep blue body with a radial falloff,
 *   3. cyan glow welling up from the bottom (brightens on hover),
 *   4. a white gloss cap over the top half,
 *   5. a thin inner light edge, then the label with a drop shadow.
 * Hover fades in over a short animation; press darkens and nudges the label.
 */
class GlassButton : public QPushButton
{
    Q_OBJECT

public:
    explicit GlassButton(QWidget * parent = nullptr);
    explicit GlassButton(const QString & text, QWidget * parent = nullptr);

    QSize sizeHint() const override;
    QSize minimumSizeHint() const override;

protected:
    void paintEvent(QPaintEvent * event) override;
    void enterEvent(QEnterEvent * event) override;
    void leaveEvent(QEvent * event) override;

private:
    void init();
    void animate_hover_to(qreal target);

    qreal hover_level = 0.0;                    ///< 0 = idle, 1 = fully hovered
    QVariantAnimation * hover_anim = nullptr;
};

#endif // GLASSBUTTON_H
