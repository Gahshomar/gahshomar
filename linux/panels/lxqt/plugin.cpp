/* The LXQt panel plugin: today's Persian date, and the month in a popup. */
#include <ilxqtpanelplugin.h>

#include <QStyleOptionToolButton>
#include <QStylePainter>
#include <QToolButton>
#include <QWindow>

#include "month.h"

/* The date, as text; turned on a panel at the side of the screen, as LXQt's clock. */
class Date : public QToolButton {
public:
  Qt::Edge edge = Qt::BottomEdge;
  Date() {
    setAutoRaise(true);
    setToolButtonStyle(Qt::ToolButtonTextOnly);
    setSizePolicy(QSizePolicy::Preferred, QSizePolicy::Expanding);
  }
  bool turned() const { return edge == Qt::LeftEdge || edge == Qt::RightEdge; }
  QSize sizeHint() const override { return turned() ? QToolButton::sizeHint().transposed() : QToolButton::sizeHint(); }
  QSize minimumSizeHint() const override { return sizeHint(); }

protected:
  void paintEvent(QPaintEvent *e) override {
    if (!turned())
      return QToolButton::paintEvent(e);
    QStylePainter p(this);
    QStyleOptionToolButton option;
    initStyleOption(&option);
    option.rect = QRect(QPoint(), size().transposed());
    if (edge == Qt::LeftEdge) {
      p.translate(0, height());
      p.rotate(-90);
    } else {
      p.translate(width(), 0);
      p.rotate(90);
    }
    p.drawComplexControl(QStyle::CC_ToolButton, option);
  }
};

class GahshomarPlugin : public QObject, public ILXQtPanelPlugin {
  Q_OBJECT
public:
  explicit GahshomarPlugin(const ILXQtPanelPluginStartupInfo &info) : ILXQtPanelPlugin(info) {
    connect(&m_month, &Month::today, this, [this](const QString &text, const QString &longDate) {
      m_date.setText(text);
      m_date.setToolTip(longDate);
      m_date.setLayoutDirection(m_month.isPersian() ? Qt::RightToLeft : Qt::LeftToRight);
      m_date.updateGeometry();
    });
    connect(&m_month, &Month::done, &m_month, &QWidget::hide);
    connect(&m_month, &Month::resized, this, &GahshomarPlugin::place);
    connect(&m_date, &QToolButton::clicked, this, [this] {
      if (m_month.isVisible())
        return m_month.hide();
      m_month.reset();
      place();
      willShowWindow(&m_month);
      m_month.winId();
      m_month.windowHandle()->setTransientParent(m_date.window()->windowHandle());
      m_month.show();
      m_month.activateWindow();
    });
    realign();
  }
  QString themeId() const override { return QStringLiteral("Gahshomar"); }
  Flags flags() const override { return PreferRightAlignment | HaveConfigDialog; }
  QWidget *widget() override { return &m_date; }
  /* "Configure" in the panel's menu: the app's own settings. */
  QDialog *configureDialog() override {
    m_month.openApp(QStringLiteral("--settings"));
    return nullptr;
  }
  void realign() override {
    switch (panel()->position()) {
      case ILXQtPanel::PositionLeft: m_date.edge = Qt::LeftEdge; break;
      case ILXQtPanel::PositionRight: m_date.edge = Qt::RightEdge; break;
      default: m_date.edge = Qt::BottomEdge;
    }
    m_date.updateGeometry();
  }

private:
  void place() { m_month.move(calculatePopupWindowPos(m_month.size()).topLeft()); }
  Date m_date;
  Month m_month;
};

class GahshomarLibrary : public QObject, public ILXQtPanelPluginLibrary {
  Q_OBJECT
  Q_PLUGIN_METADATA(IID "lxqt.org/Panel/PluginInterface/3.0")
  Q_INTERFACES(ILXQtPanelPluginLibrary)
public:
  ILXQtPanelPlugin *instance(const ILXQtPanelPluginStartupInfo &info) const override { return new GahshomarPlugin(info); }
};

#include "plugin.moc"
