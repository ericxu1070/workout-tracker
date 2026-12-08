#pragma once

#include <QColor>
#include <QVariantMap>
#include <QVector>

struct Palette {
    bool dark = true;
    QColor bg, elevated, fg, fg2, accent, onAccent, red;
    QVector<QColor> glows;
    double chromeAlpha = 1;
    QColor thumb;

    bool glass() const { return !glows.isEmpty(); }
    QColor fg3() const;
    QColor separator() const;
    QColor fill() const;
    QColor fillPressed() const;
    QColor pill() const;
    QColor card() const;
    QColor bar() const;
    QVector<QColor> surfaces() const;
    Palette glassed() const;
    bool textReads() const;
    QVariantMap toMap() const;

    static Palette parse(const QVariantMap &colors);
};

double contrast(const QColor &a, const QColor &b);
QColor over(const QColor &top, const QColor &under);
QColor clearGlass(bool dark);
