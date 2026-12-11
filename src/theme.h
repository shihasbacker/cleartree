#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantMap>

// Follows the Omarchy theme live: its whole palette, whether it is light or
// dark, and Hyprland's window rounding as radius. Without Omarchy it uses
// Cleartree's own palettes, light or dark as the desktop prefers.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(QColor background READ background NOTIFY changed)
    Q_PROPERTY(QColor foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QVariantMap colors READ colors NOTIFY changed)
    Q_PROPERTY(bool light READ light NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    // "system" follows the Omarchy theme, or without one the desktop's light
    // or dark preference; "light" and "dark" keep the Omarchy theme only
    // while it matches, and use Cleartree's own palette otherwise.
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY changed)
    // Whether an Omarchy theme was found to follow.
    Q_PROPERTY(bool omarchy READ omarchy NOTIFY changed)

public:
    // Tests pass a temp directory, a fake hyprctl, and their own event socket.
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {},
                   const QString &hyprlandEvents = {});
    ~Theme() override;

    QColor accent() const { return color("accent"); }
    QColor accentForeground() const;
    QColor background() const { return color("background"); }
    QColor foreground() const { return color("foreground"); }
    QVariantMap colors() const;
    bool light() const { return m_light; }
    int radius() const { return m_radius; }
    QString mode() const { return m_mode; }
    bool omarchy() const { return !m_themeColors.isEmpty(); }
    // The desktop's own palette, whatever the window's mode: the Omarchy
    // theme's, or without one Cleartree's own in the brightness the desktop
    // prefers. For what the desktop shows rather than the window, like the
    // app's icon.
    QHash<QString, QColor> desktopColors() const;
    bool desktopLight() const;
    void setMode(const QString &mode);

    struct Palette {
        QHash<QString, QColor> colors;
        bool light = false;
    };
    static Palette readThemeColors(const QString &path);

signals:
    void changed();

private:
    QColor color(const QString &key) const;
    void reload();
    void apply();
    void refreshRounding();

    QString m_directory;
    QHash<QString, QColor> m_colors;
    bool m_light = false;
    // The Omarchy theme's own palette, before the mode is applied.
    QHash<QString, QColor> m_themeColors;
    bool m_themeLight = false;
    QString m_mode = "system";
    // Where the mode is remembered; empty in tests, which never save it.
    QString m_modePath;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    bool m_roundingAgain = false;
    QProcess m_roundingProcess;
    QTimer m_roundingTimeout;
    QLocalSocket m_events;
    QTimer m_reconnect;
};
