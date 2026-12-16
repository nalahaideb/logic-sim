/**
 * @file faceplate.h
 * @brief The start menu's faceplate: molded plastic windows, engraved titles and the logo nameplate.
 *
 * The plastic and ink match the Sandbox's sidebar (Theme.qml: plastic*, panelText*), so both look
 * molded from the same plastic.
 */

#ifndef FACEPLATE_H
#define FACEPLATE_H

#include <QColor>
#include <QLabel>

namespace faceplate
{
    /// The faceplate plastics (Theme.qml plasticPebble / plasticKhaki / plasticSeafoam).
    inline const QColor PEBBLE{0xbd, 0xb7, 0xa8};    ///< warm pebble gray (IBM System/360 era)
    inline const QColor KHAKI{0xa9, 0x9d, 0x84};     ///< khaki / tan (Commodore 64)
    inline const QColor SEAFOAM{0x8d, 0xb5, 0xa8};   ///< control-room seafoam
    inline const QColor & PLASTIC = PEBBLE;          ///< the one in use (Theme.plastic)

    /// Gives @p window (and everything in it) a molded plastic background and dark lettering.
    void apply(QWidget * window);

    /// A tile of matte plastic that repeats without seams (fixed seed: always the same).
    QPixmap molded_plastic();
}

/**
 * @class EngravedLabel
 * @brief A QLabel whose text is cut into the faceplate: dark bold capitals whose lower edge catches
 *        the light. Promote a title QLabel to it in Designer.
 */
class EngravedLabel : public QLabel
{
    Q_OBJECT

public:
    using QLabel::QLabel;
    QSize sizeHint() const override;

protected:
    void paintEvent(QPaintEvent * event) override;

private:
    QFont lettering() const;
};

/**
 * @class Nameplate
 * @brief A QLabel drawn as a manufacturer's badge screwed onto the faceplate: a dark plastic plate with
 *        a screw at each end and the text inlaid in silver, as typed (not forced to capitals). Promote the
 *        logo QLabel to it in Designer.
 */
class Nameplate : public QLabel
{
    Q_OBJECT

public:
    using QLabel::QLabel;
    QSize sizeHint() const override;

protected:
    void paintEvent(QPaintEvent * event) override;

private:
    QFont lettering() const;
};

#endif // FACEPLATE_H
