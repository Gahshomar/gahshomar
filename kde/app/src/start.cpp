// The process start: a QApplication (KDE's desktop Qt Quick style draws with QStyle, so it
// needs widgets), the app's identity for Plasma (window icon, task manager entry, portal file
// dialogs), and the QML window. Rust's main() calls this.
#include <QApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>

static const auto kBus = QStringLiteral("org.gahshomar.Gahshomar.Kde");
static const auto kPath = QStringLiteral("/org/gahshomar/Gahshomar/Kde");
static const auto kIface = QStringLiteral("org.gahshomar.Gahshomar.Kde1");

// One window: a second `gahshomar-kde [YYYY-MM-DD | --new | --settings]` hands its argument to the
// running app over D-Bus (method Activate) and exits; the window comes forward.
class Activator : public QDBusVirtualObject
{
public:
    explicit Activator(QQmlApplicationEngine *engine)
        : m_engine(engine)
    {
    }
    QString introspect(const QString &) const override
    {
        return QStringLiteral("<interface name=\"org.gahshomar.Gahshomar.Kde1\"><method name=\"Activate\"><arg name=\"arg\" type=\"s\" direction=\"in\"/></method></interface>");
    }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.interface() != kIface || message.member() != QLatin1String("Activate")) {
            return false;
        }
        const auto args = message.arguments();
        activate(m_engine, args.isEmpty() ? QString() : args.first().toString());
        connection.send(message.createReply());
        return true;
    }
    static void activate(QQmlApplicationEngine *engine, const QString &arg)
    {
        const auto roots = engine->rootObjects();
        if (!roots.isEmpty()) {
            QMetaObject::invokeMethod(roots.first(), "activate", Q_ARG(QVariant, arg));
        }
    }

private:
    QQmlApplicationEngine *m_engine;
};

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
    const QString arg = app.arguments().value(1);
    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && bus.interface()->isServiceRegistered(kBus)) {
        auto call = QDBusMessage::createMethodCall(kBus, kPath, kIface, QStringLiteral("Activate"));
        call << arg;
        if (bus.call(call, QDBus::Block, 5000).type() == QDBusMessage::ReplyMessage) {
            return 0;
        }
    }
    QQmlApplicationEngine engine;
    Activator activator(&engine);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl(QString::fromUtf8(qml)));
    if (bus.isConnected()) {
        bus.registerVirtualObject(kPath, &activator);
        bus.registerService(kBus);
    }
    if (!arg.isEmpty()) {
        Activator::activate(&engine, arg);
    }
    return app.exec();
}

// Persian is right to left: Kirigami, popups and dialogs follow the application's direction.
extern "C" void gahshomar_kde_set_rtl(bool rtl)
{
    QGuiApplication::setLayoutDirection(rtl ? Qt::RightToLeft : Qt::LeftToRight);
}
