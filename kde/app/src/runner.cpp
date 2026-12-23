// `gahshomar-kde --krunner`: Gahshomar's KRunner plugin, a D-Bus runner (org.kde.krunner1)
// that D-Bus starts when Plasma's search first asks. The model (Rust, model/src/search.rs)
// finds the results; here they are sent to KRunner, each with its day's Persian date page as
// the icon (drawn with Qt, which shapes Persian text), and running one opens the app on it.
#include <QByteArray>
#include <QColor>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVirtualObject>
#include <QDir>
#include <QFont>
#include <QGuiApplication>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>

extern "C" char *gahshomar_kde_search(const char *query);
extern "C" void gahshomar_kde_free(char *s);

namespace
{
// The session's QT_QPA_PLATFORM before the runner switched itself to offscreen (null: unset).
QString s_platform;
struct RemoteMatch {
    QString id, text, iconName;
    int type = 0;
    double relevance = 0;
    QVariantMap properties;
};
struct RemoteAction {
    QString id, text, iconName;
};
struct RemoteImage {
    int width = 0, height = 0, rowStride = 0;
    bool hasAlpha = true;
    int bitsPerSample = 8, channels = 4;
    QByteArray data;
};
}
Q_DECLARE_METATYPE(RemoteMatch)
Q_DECLARE_METATYPE(RemoteAction)
Q_DECLARE_METATYPE(RemoteImage)

QDBusArgument &operator<<(QDBusArgument &a, const RemoteMatch &m)
{
    a.beginStructure();
    a << m.id << m.text << m.iconName << m.type << m.relevance << m.properties;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, RemoteMatch &m)
{
    a.beginStructure();
    a >> m.id >> m.text >> m.iconName >> m.type >> m.relevance >> m.properties;
    a.endStructure();
    return a;
}
QDBusArgument &operator<<(QDBusArgument &a, const RemoteAction &x)
{
    a.beginStructure();
    a << x.id << x.text << x.iconName;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, RemoteAction &x)
{
    a.beginStructure();
    a >> x.id >> x.text >> x.iconName;
    a.endStructure();
    return a;
}
QDBusArgument &operator<<(QDBusArgument &a, const RemoteImage &i)
{
    a.beginStructure();
    a << i.width << i.height << i.rowStride << i.hasAlpha << i.bitsPerSample << i.channels << i.data;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, RemoteImage &i)
{
    a.beginStructure();
    a >> i.width >> i.height >> i.rowStride >> i.hasAlpha >> i.bitsPerSample >> i.channels >> i.data;
    a.endStructure();
    return a;
}

namespace
{
// The text colour of the user's colour scheme (KRunner's list is a View), so the page reads
// on light and dark themes alike.
QColor inkColor()
{
    const QString file = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("kdeglobals"));
    if (!file.isEmpty()) {
        QSettings kdeglobals(file, QSettings::IniFormat);
        const QStringList rgb = kdeglobals.value(QStringLiteral("Colors:View/ForegroundNormal")).toStringList();
        if (rgb.size() >= 3) {
            return QColor(rgb[0].toInt(), rgb[1].toInt(), rgb[2].toInt());
        }
    }
    return QColor(0x23, 0x26, 0x29);
}

// A desk-calendar page: the month on the band, the day under it (as the Plasma applet draws it).
QImage datePage(const QString &month, const QString &day, int size)
{
    QImage img(size, size, QImage::Format_RGBA8888_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing);
    p.setRenderHint(QPainter::TextAntialiasing);
    const QColor ink = inkColor();
    const QColor paper = ink.lightness() > 128 ? QColor(0x20, 0x20, 0x20) : QColor(Qt::white);
    const qreal s = size * 0.86, x0 = (size - s) / 2, r = s * 0.12, band = s * 0.3;
    const QRectF page(x0, x0, s, s);
    QPainterPath outline;
    outline.addRoundedRect(page, r, r);
    p.fillPath(outline, paper);
    p.setClipPath(outline);
    p.fillRect(QRectF(x0, x0, s, band), ink);
    p.setClipping(false);
    p.setPen(QPen(ink, qMax(1.0, s / 16)));
    p.drawPath(outline);

    QFont f = QGuiApplication::font();
    f.setBold(true);
    auto fit = [&](const QString &text, QRectF box, qreal start) {
        f.setPixelSize(int(start));
        while (f.pixelSize() > 5 && QFontMetricsF(f).horizontalAdvance(text) > box.width() - 2) {
            f.setPixelSize(f.pixelSize() - 1);
        }
        p.setFont(f);
        p.drawText(box, Qt::AlignCenter, text);
    };
    p.setPen(paper);
    fit(month, QRectF(x0, x0, s, band), band * 0.78);
    p.setPen(ink);
    fit(day, QRectF(x0, x0 + band, s, s - band), (s - band) * 0.78);
    p.end();
    return img.convertToFormat(QImage::Format_RGBA8888);
}

RemoteImage remoteImage(const QImage &img)
{
    RemoteImage r;
    r.width = img.width();
    r.height = img.height();
    r.rowStride = int(img.bytesPerLine());
    r.data = QByteArray(reinterpret_cast<const char *>(img.constBits()), int(img.sizeInBytes()));
    return r;
}

class Runner : public QDBusVirtualObject
{
public:
    Runner()
    {
        // D-Bus started this process for Plasma's search; it leaves when nobody has asked for a while.
        m_idle.setInterval(10 * 60 * 1000);
        m_idle.setSingleShot(true);
        QObject::connect(&m_idle, &QTimer::timeout, qApp, &QCoreApplication::quit);
        m_idle.start();
    }
    QString introspect(const QString &) const override
    {
        return QStringLiteral(
            "<interface name=\"org.kde.krunner1\">"
            "<method name=\"Actions\"><arg type=\"a(sss)\" direction=\"out\"/></method>"
            "<method name=\"Match\"><arg name=\"query\" type=\"s\" direction=\"in\"/><arg type=\"a(sssida{sv})\" direction=\"out\"/></method>"
            "<method name=\"Run\"><arg name=\"matchId\" type=\"s\" direction=\"in\"/><arg name=\"actionId\" type=\"s\" direction=\"in\"/></method>"
            "<method name=\"SetActivationToken\"><arg name=\"token\" type=\"s\" direction=\"in\"/></method>"
            "<method name=\"Teardown\"/>"
            "</interface>");
    }
    bool handleMessage(const QDBusMessage &msg, const QDBusConnection &bus) override
    {
        if (msg.interface() != QLatin1String("org.kde.krunner1")) {
            return false;
        }
        m_idle.start();
        const QString member = msg.member();
        const QVariantList args = msg.arguments();
        if (member == QLatin1String("Match")) {
            bus.send(msg.createReply(QVariant::fromValue(match(args.value(0).toString()))));
        } else if (member == QLatin1String("Actions")) {
            bus.send(msg.createReply(QVariant::fromValue(QList<RemoteAction>())));
        } else if (member == QLatin1String("Run")) {
            run(args.value(0).toString());
            bus.send(msg.createReply());
        } else if (member == QLatin1String("SetActivationToken")) {
            m_token = args.value(0).toString();
            bus.send(msg.createReply());
        } else if (member == QLatin1String("Teardown")) {
            bus.send(msg.createReply());
        } else {
            return false;
        }
        return true;
    }

private:
    QList<RemoteMatch> match(const QString &query)
    {
        char *json = gahshomar_kde_search(query.toUtf8().constData());
        const QJsonArray hits = QJsonDocument::fromJson(QByteArray(json)).array();
        gahshomar_kde_free(json);
        QList<RemoteMatch> out;
        for (const auto &v : hits) {
            const QJsonObject h = v.toObject();
            RemoteMatch m;
            m.id = h.value(QLatin1String("iso")).toString();
            m.text = h.value(QLatin1String("title")).toString();
            m.iconName = QStringLiteral("org.gahshomar.Gahshomar");
            m.type = 70; // a helpful match, ranked with the other runners' results
            m.relevance = h.value(QLatin1String("relevance")).toDouble();
            m.properties.insert(QStringLiteral("subtext"), h.value(QLatin1String("sub")).toString());
            const QImage page = datePage(h.value(QLatin1String("month")).toString(), h.value(QLatin1String("day")).toString(), 64);
            m.properties.insert(QStringLiteral("icon-data"), QVariant::fromValue(remoteImage(page)));
            out << m;
        }
        return out;
    }
    void run(const QString &iso)
    {
        QProcess p;
        p.setProgram(QCoreApplication::applicationFilePath());
        p.setArguments({iso});
        // The app gets the session's own environment: not this process's offscreen platform.
        auto env = QProcessEnvironment::systemEnvironment();
        if (s_platform.isNull())
            env.remove(QStringLiteral("QT_QPA_PLATFORM"));
        else
            env.insert(QStringLiteral("QT_QPA_PLATFORM"), s_platform);
        if (!m_token.isEmpty()) {
            env.insert(QStringLiteral("XDG_ACTIVATION_TOKEN"), m_token);
            m_token.clear();
        }
        p.setProcessEnvironment(env);
        p.startDetached();
    }
    QTimer m_idle;
    QString m_token;
};
}

extern "C" int gahshomar_kde_runner(int argc, char **argv)
{
    // No window: draw the icons off screen (the app it starts keeps the session's platform).
    if (qEnvironmentVariableIsSet("QT_QPA_PLATFORM"))
        s_platform = qEnvironmentVariable("QT_QPA_PLATFORM");
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    qDBusRegisterMetaType<RemoteMatch>();
    qDBusRegisterMetaType<QList<RemoteMatch>>();
    qDBusRegisterMetaType<RemoteAction>();
    qDBusRegisterMetaType<QList<RemoteAction>>();
    qDBusRegisterMetaType<RemoteImage>();
    // Offscreen has no platform theme: take the user's font from kdeglobals for the pages.
    const QString file = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("kdeglobals"));
    if (!file.isEmpty()) {
        QFont f;
        if (f.fromString(QSettings(file, QSettings::IniFormat).value(QStringLiteral("General/font")).toStringList().join(QLatin1Char(',')))) {
            QGuiApplication::setFont(f);
        }
    }
    Runner runner;
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerVirtualObject(QStringLiteral("/runner"), &runner) || !bus.registerService(QStringLiteral("org.gahshomar.Gahshomar.KRunner"))) {
        qWarning("gahshomar: the KRunner service is already running");
        return 1;
    }
    return app.exec();
}

