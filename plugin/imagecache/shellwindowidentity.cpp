#include "shellwindowidentity.hpp"

#include <QEvent>
#include <QGuiApplication>
#include <QWindow>
#include <QtWaylandClient/private/qwaylandshellsurface_p.h>
#include <QtWaylandClient/private/qwaylandwindow_p.h>

ShellWindowIdentity::ShellWindowIdentity(QObject* parent) : QObject(parent) {
    if (QGuiApplication::platformName().startsWith(QStringLiteral("wayland")))
        qGuiApp->installEventFilter(this);
}

bool ShellWindowIdentity::eventFilter(QObject* watched, QEvent* event) {
    if (event->type() != QEvent::Show && event->type() != QEvent::Expose
        && event->type() != QEvent::WindowTitleChange)
        return false;

    auto* window = qobject_cast<QWindow*>(watched);
    if (!window || !window->handle())
        return false;

    QString appId;
    if (window->title() == QStringLiteral("SownteeShell Settings"))
        appId = QStringLiteral("sownteeshell-settings");
    else if (window->title() == QStringLiteral("SownteeShell Calendar"))
        appId = QStringLiteral("sownteeshell-calendar");
    else
        return false;

    auto* waylandWindow = static_cast<QtWaylandClient::QWaylandWindow*>(window->handle());
    if (auto* surface = waylandWindow->shellSurface())
        surface->setAppId(appId);
    return false;
}
