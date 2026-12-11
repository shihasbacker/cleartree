#pragma once

#include <QByteArray>
#include <QColor>
#include <QHash>
#include <QString>

class Theme;

// Cleartree's icon, three diff lines beside a gutter, in a palette's colors:
// its background for the tile and its foreground, faintly, for the tile's rim,
// the accent for the gutter, and green and red for the added and removed
// lines. The unchanged line between them is mixed from the background and
// foreground, as a theme's own muted grey can all but vanish into its
// background. The keys a palette leaves out keep share/cleartree.svg's own
// colors.
QByteArray appIconSvg(const QHash<QString, QColor> &palette);

// Whether an SVG is Cleartree's own icon, in any colors: the packaged one, or
// one appIconSvg drew.
bool isAppIconSvg(const QByteArray &svg);

// Keeps the icon in the desktop's colors. Under Omarchy, the launcher's icon
// is its icon set's to draw, as for Omarchy's own apps: Cleartree puts its
// drawing for the papercraft set, share/omarchy/cleartree.svg.tpl, among the
// user's icons, and Omarchy draws it in each theme. Without Omarchy, or under
// a set without it, Cleartree draws its own icon in the desktop's light or
// dark palette, for the window and the launcher both.
void followThemeWithIcon(Theme &theme);
