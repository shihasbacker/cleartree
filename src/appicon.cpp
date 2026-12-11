#include "appicon.h"

#include "theme.h"

#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QImageReader>
#include <QPixmap>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

#include <memory>

namespace {

const QRegularExpression &hexColor() {
    static const QRegularExpression hex("#[0-9a-fA-F]{6}");
    return hex;
}

QByteArray bundledIcon() {
    QFile file(":/cleartree.svg");
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QColor mix(const QColor &a, const QColor &b, double t) {
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t, a.greenF() + (b.greenF() - a.greenF()) * t,
                            a.blueF() + (b.blueF() - a.blueF()) * t);
}

QByteArray readFile(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// Whether the file had to change.
bool writeFile(const QString &path, const QByteArray &contents) {
    if (QFileInfo::exists(path) && readFile(path) == contents)
        return false;
    QDir().mkpath(QFileInfo(path).path());
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size() && file.commit();
}

// Under Omarchy's papercraft icon set, which Cleartree has a drawing for,
// gives the launcher's icon over to Omarchy, and says whether it did.
// Omarchy draws the user's icons on every theme switch, even with Cleartree
// closed, and links each one in where the launcher looks, but only where no
// icon is yet: so one of Cleartree's own there goes first. A link, or an icon
// that isn't Cleartree's, stays as it is.
bool letOmarchyDrawTheIcon(const QString &launcher) {
    const QString draw = QStandardPaths::findExecutable("omarchy-theme-set-icons");
    const QString state = QDir::homePath() + "/.local/state/omarchy/current";
    const QString set = QString::fromUtf8(readFile(state + "/icons.name")).trimmed();
    if (draw.isEmpty() || (!set.isEmpty() && set != "papercraft"))
        return false;
    QFile drawing(":/omarchy/cleartree.svg.tpl");
    if (!drawing.open(QIODevice::ReadOnly))
        return false;
    bool redraw = writeFile(QDir::homePath() + "/.config/omarchy/icons/papercraft/cleartree.svg.tpl", drawing.readAll());
    const QFileInfo info(launcher);
    if (!info.exists() && !info.isSymLink())
        redraw = true;
    else if (!info.isSymLink() && isAppIconSvg(readFile(launcher)))
        redraw = QFile::remove(launcher) || redraw;
    if (redraw || !QFileInfo::exists(state + "/icons/cleartree.svg"))
        QProcess::startDetached(draw, {});
    return true;
}

} // namespace

QByteArray appIconSvg(const QHash<QString, QColor> &palette) {
    const QString svg = QString::fromUtf8(bundledIcon());
    if (svg.isEmpty())
        return {};
    QHash<QString, QColor> colors = palette;
    if (palette.contains("background") && palette.contains("foreground"))
        colors.insert("line", mix(palette.value("background"), palette.value("foreground"), 0.35));
    // Each of the drawing's own colors and the palette key that takes its
    // place, swapped in one pass so a new color is never swapped again.
    static const QHash<QString, QString> keys{
        {"#1a1b26", "background"}, {"#c0caf5", "foreground"}, {"#ffd60a", "accent"},
        {"#9ece6a", "green"},      {"#565f89", "line"},       {"#f7768e", "red"},
    };
    QString out;
    qsizetype from = 0;
    for (auto it = hexColor().globalMatch(svg); it.hasNext();) {
        const auto match = it.next();
        const QString key = keys.value(match.captured().toLower());
        out += svg.mid(from, match.capturedStart() - from);
        out += colors.contains(key) ? colors.value(key).name() : match.captured();
        from = match.capturedEnd();
    }
    out += svg.mid(from);
    return out.toUtf8();
}

bool isAppIconSvg(const QByteArray &svg) {
    const auto shape = [](const QByteArray &drawing) { return QString::fromUtf8(drawing).replace(hexColor(), "#"); };
    const QByteArray bundled = bundledIcon();
    return !bundled.isEmpty() && shape(svg) == shape(bundled);
}

void followThemeWithIcon(Theme &theme) {
    // `omarchy agent look app` can show the window in a theme the desktop
    // isn't using, so the launcher's icon is left alone then.
    const bool preview = qEnvironmentVariableIsSet("OMARCHY_LOOK_SCREENSHOT");
    const QString launcher = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                           + "/icons/hicolor/scalable/apps/cleartree.svg";
    const bool omarchyDraws = !preview && theme.omarchy() && letOmarchyDrawTheIcon(launcher);
    // One drawing shared by the first call and every theme change after it.
    auto last = std::make_shared<QByteArray>();
    auto update = [&theme, preview, omarchyDraws, launcher, last] {
        const QByteArray svg = appIconSvg(theme.desktopColors());
        if (svg.isEmpty() || svg == *last)
            return;
        *last = svg;

        QIcon icon;
        for (const int size : {16, 24, 32, 48, 64, 128, 256}) {
            QBuffer buffer(last.get());
            QImageReader reader(&buffer, "svg");
            reader.setScaledSize(QSize(size, size));
            if (const QImage image = reader.read(); !image.isNull())
                icon.addPixmap(QPixmap::fromImage(image));
        }
        if (!icon.isNull())
            QGuiApplication::setWindowIcon(icon);

        // The launcher's icon is redrawn only where it is Cleartree's own:
        // never over a link or an icon of the user's.
        const QFileInfo info(launcher);
        if (preview || omarchyDraws || info.isSymLink() || (info.exists() && !isAppIconSvg(readFile(launcher))))
            return;
        writeFile(launcher, svg);
    };
    QObject::connect(&theme, &Theme::changed, &theme, update);
    update();
}
