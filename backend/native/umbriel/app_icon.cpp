#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QIcon>
#include <QPainter>
#include <QSettings>
#include <QStandardPaths>

static QString themeKey(const char *input) {
    const QByteArray key(input);
    if (key.size() > 255 || key.contains('/') || key == "." || key == "..")
        return {};
    return QString::fromUtf8(key);
}

static QString iconTheme() {
    const auto theme = qEnvironmentVariable("QS_ICON_THEME");
    if (!theme.isEmpty())
        return theme;
    const auto config = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, "qt6ct/qt6ct.conf");
    if (!config.isEmpty()) {
        const QSettings settings(config, QSettings::IniFormat);
        return settings.value("Appearance/icon_theme").toString();
    }
    return {};
}

static QString desktopIcon(const QString &appId) {
    if (appId.isEmpty())
        return {};

    const auto name = appId + ".desktop";
    const auto exact = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, name);
    if (!exact.isEmpty()) {
        const QSettings entry(exact, QSettings::IniFormat);
        return entry.value("Desktop Entry/Icon").toString();
    }

    QString fallback;
    const auto directories = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const auto &path : directories) {
        const QDir directory(path);
        const auto files = directory.entryList({"*.desktop"}, QDir::Files | QDir::Readable);
        for (const auto &file : files) {
            const QSettings entry(directory.filePath(file), QSettings::IniFormat);
            const auto icon = entry.value("Desktop Entry/Icon").toString();
            if (icon.isEmpty())
                continue;
            if (file.compare(name, Qt::CaseInsensitive) == 0)
                return icon;
            if (entry.value("Desktop Entry/StartupWMClass").toString().compare(appId, Qt::CaseInsensitive) == 0)
                return icon;
            if (fallback.isEmpty() && (file.endsWith("." + name, Qt::CaseInsensitive)
                    || entry.value("Desktop Entry/Name").toString().compare(appId, Qt::CaseInsensitive) == 0))
                fallback = icon;
        }
    }
    return fallback;
}

int main(int argc, char **argv) {
    if (argc != 4)
        return 1;
    const int size = QByteArray(argv[1]).toInt();
    if (size < 1 || size > 256)
        return 1;
    auto appId = themeKey(argv[2]);
    const auto iconName = themeKey(argv[3]);
    if (appId.endsWith(".desktop", Qt::CaseInsensitive))
        appId.chop(8);

    // Never pass client-supplied IDs to Qt's command-line parser or open a display.
    qputenv("QT_QPA_PLATFORM", "offscreen");
    qunsetenv("QT_QPA_PLATFORMTHEME");
    int qtArgc = 1;
    char *qtArgv[] = {argv[0], nullptr};
    QGuiApplication application(qtArgc, qtArgv);
    const auto theme = iconTheme();
    auto directories = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, "icons",
                                                QStandardPaths::LocateDirectory);
    directories.prepend(QDir::home().filePath(".icons"));
    QIcon::setThemeSearchPaths(directories);
    QIcon::setThemeName(theme.isEmpty() ? "hicolor" : theme);
    QIcon::setFallbackSearchPaths(QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, "pixmaps",
                                                           QStandardPaths::LocateDirectory));

    QStringList candidates{desktopIcon(appId), iconName, appId, appId.toLower()};
    candidates.removeAll(QString());
    candidates.removeDuplicates();
    for (const auto &key : candidates) {
        const QIcon icon = QDir::isAbsolutePath(key) ? QIcon(key) : QIcon::fromTheme(key);
        const auto pixmap = icon.pixmap(QSize(size, size), 1.0);
        if (pixmap.isNull())
            continue;

        // Umbriel reads a square, native-endian Cairo ARGB32 buffer, not a PNG.
        QImage image(size, size, QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
        QPainter painter(&image);
        painter.setRenderHint(QPainter::SmoothPixmapTransform);
        const auto extent = pixmap.size().scaled(image.size(), Qt::KeepAspectRatio);
        QRect target(QPoint(), extent);
        target.moveCenter(image.rect().center());
        painter.drawPixmap(target, pixmap);
        painter.end();

        QFile output;
        if (!output.open(stdout, QIODevice::WriteOnly))
            return 1;
        const auto bytes = image.sizeInBytes();
        return output.write(reinterpret_cast<const char *>(image.constBits()), bytes) == bytes && output.flush() ? 0 : 1;
    }
    return 1;
}
