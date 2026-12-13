// The host for this desktop's apps: qs-settings, qs-deaddrop, qs-almanac,
// qs-agentbay, qs-chat, qs-depot, qs-music, qs-reactor, qs-specter, qs-folio. One source, one binary per app (CMakeLists.txt);
// QS_APP names the app, and its QML lives in quickshell/<QS_APP>/.
//
// Not Quickshell configs, so each is an ordinary window the compositor tiles
// and focuses like any other app. They still draw with common/ unchanged:
// shim/ stands in for the slice of Quickshell that common/ uses. The QML is
// read from disk at runtime, so editing a page needs a restart, not a rebuild.
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QtQml/QQmlExtensionPlugin>
#include "shim/qscore.h"
#ifdef QS_WEBENGINE
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#endif

Q_IMPORT_QML_PLUGIN(QuickshellPlugin)
Q_IMPORT_QML_PLUGIN(Quickshell_IoPlugin)

int main(int argc, char *argv[]) {
    QQuickWindow::setDefaultAlphaBuffer(true);   // the glass card over blur
    // Native file dialogs (qs-chat's ATTACH) through the desktop portal, unless
    // a theme was chosen already.
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORMTHEME"))
        qputenv("QT_QPA_PLATFORMTHEME", "xdgdesktopportal");
#ifdef QS_WEBENGINE
    // Apple Music streams are Widevine-encrypted; Google Chrome's package
    // carries the CDM, and QtWebEngine loads it from there.
    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", qgetenv("QTWEBENGINE_CHROMIUM_FLAGS") +
            " --widevine-path=/opt/google/chrome/WidevineCdm/_platform_specific/linux_x64/libwidevinecdm.so");
    QtWebEngineQuick::initialize();   // before the application object
#endif
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("qs-" QS_APP));
    app.setDesktopFileName(QStringLiteral("qs-" QS_APP));   // Wayland app id
    qsShellDir() = QStringLiteral(QS_ROOT "/" QS_APP);

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed,
                     &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl::fromLocalFile(qsShellDir() + QStringLiteral("/Main.qml")));
    return app.exec();
}
