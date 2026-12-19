// The process start: a QApplication (KDE's desktop Qt Quick style draws with QStyle, so it
// needs widgets), the app's identity for Plasma (window icon, task manager entry, portal file
// dialogs), and the QML window. Rust's main() calls this.
#include <QApplication>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>

extern "C" int gahshomar_kde_start(int argc, char **argv, const char *rtl, const char *qml)
{
    QApplication::setDesktopFileName(QStringLiteral("org.gahshomar.Gahshomar"));
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("gahshomar"));
    QApplication::setOrganizationDomain(QStringLiteral("gahshomar.org"));
    QApplication::setApplicationDisplayName(QStringLiteral("Gahshomar"));
    QApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("org.gahshomar.Gahshomar"), QIcon::fromTheme(QStringLiteral("view-calendar"))));
    if (QQuickStyle::name().isEmpty()) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }
    if (rtl && rtl[0] == '1') {
        QApplication::setLayoutDirection(Qt::RightToLeft);
    }
    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl(QString::fromUtf8(qml)));
    return app.exec();
}

// Persian is right to left: Kirigami, popups and dialogs follow the application's direction.
extern "C" void gahshomar_kde_set_rtl(bool rtl)
{
    QGuiApplication::setLayoutDirection(rtl ? Qt::RightToLeft : Qt::LeftToRight);
}
