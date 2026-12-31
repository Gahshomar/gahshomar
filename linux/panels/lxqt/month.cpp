#include "month.h"

#include <QButtonGroup>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QGridLayout>
#include <QJsonDocument>
#include <QLabel>
#include <QMenu>
#include <QPainter>
#include <QProcess>
#include <QPushButton>
#include <QStyleOption>
#include <QStylePainter>
#include <QTimer>
#include <QToolButton>
#include <QWidgetAction>

static const QString NAME = QStringLiteral("org.gahshomar.Gahshomar.Service");
static const QString PATH = QStringLiteral("/org/gahshomar/Gahshomar/Service");
static const QString INTERFACE = QStringLiteral("org.gahshomar.Gahshomar.Service1");
/* Owned while a panel shows the date: the tray icon steps aside (linux/cli/src/tray.rs). */
static const QString APPLET = QStringLiteral("org.gahshomar.Gahshomar.Applet");
static const uint COMING_DAYS = 60;
static const int COMING_SHOWN = 3;
/* The same event and occasion marks as on every platform; all else is the theme's. */
static const QColor EVENT(0xe6, 0x61, 0x00), OCCASION(0x91, 0x41, 0xac);

static int applets; /* a panel may hold more than one */

namespace {

QFont scaled(const QWidget *w, double by, bool bold = false) {
  QFont f = w->font();
  f.setPointSizeF(f.pointSizeF() * by);
  f.setStyleName({}); /* "Regular" would make Qt thicken it instead of taking the bold font */
  f.setBold(bold);
  return f;
}

QLabel *dim(QLabel *label) {
  label->setForegroundRole(QPalette::PlaceholderText);
  label->setFont(scaled(label, 0.9));
  return label;
}

void clear(QLayout *layout) {
  while (QLayoutItem *item = layout->takeAt(0)) {
    if (item->widget())
      item->widget()->deleteLater();
    if (item->layout())
      clear(item->layout());
    delete item;
  }
}

/* A flat button in the application's style, filled or framed in its selection colour. Not a
 * QToolButton: panel themes restyle those inside menus. */
class Cell : public QAbstractButton {
public:
  bool on = false, picked = false, other = false, event = false, occasion = false;
  Qt::Alignment alignment = Qt::AlignCenter;
  explicit Cell(const QString &text = {}) {
    setText(text);
    setAttribute(Qt::WA_Hover);
    setFocusPolicy(Qt::StrongFocus);
    setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
  }
  QSize sizeHint() const override {
    /* The width it has when bold, too. */
    const QFontMetrics m(scaled(this, 1, true));
    return {m.horizontalAdvance(text()) + 14, m.height() + 10};
  }
  QSize minimumSizeHint() const override { return sizeHint(); }

protected:
  void paintEvent(QPaintEvent *) override {
    QStylePainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    QStyleOption option;
    option.initFrom(this);
    if (isDown() || underMouse()) {
      option.state |= QStyle::State_AutoRaise | (isDown() ? QStyle::State_Sunken : QStyle::State_Raised);
      p.drawPrimitive(QStyle::PE_PanelButtonTool, option);
    }
    const QRectF box = QRectF(rect()).adjusted(1, 1, -1, -1);
    if (on) {
      p.setPen(Qt::NoPen);
      p.setBrush(palette().highlight());
      p.drawRoundedRect(box, 3, 3);
      p.setFont(scaled(this, 1, true));
    } else if (picked) {
      p.setPen(QPen(palette().color(QPalette::Highlight), 2));
      p.setBrush(Qt::NoBrush);
      p.drawRoundedRect(box, 3, 3);
    }
    p.setPen(palette().color(on ? QPalette::HighlightedText : other ? QPalette::PlaceholderText : QPalette::WindowText));
    p.drawText(rect().adjusted(7, 0, -7, 0), QStyle::visualAlignment(layoutDirection(), alignment) | Qt::AlignVCenter, text());
    if (hasFocus() && option.state & QStyle::State_KeyboardFocusChange) {
      QStyleOptionFocusRect focus;
      focus.initFrom(this);
      p.drawPrimitive(QStyle::PE_FrameFocusRect, focus);
    }
    QList<QColor> dots;
    if (event)
      dots << EVENT;
    if (occasion)
      dots << OCCASION;
    if (isRightToLeft())
      std::reverse(dots.begin(), dots.end());
    double x = width() / 2.0 - (dots.size() * 7 - 2) / 2.0;
    p.setPen(Qt::NoPen);
    p.setOpacity(other ? 0.5 : 1);
    for (const QColor &c : std::as_const(dots)) {
      p.setBrush(c);
      p.drawEllipse(QRectF(x, height() - 8, 5, 5));
      x += 7;
    }
  }
};

class Dot : public QWidget {
public:
  explicit Dot(const QColor &color) : m_color(color) { setFixedSize(8, 8); }

protected:
  void paintEvent(QPaintEvent *) override {
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(Qt::NoPen);
    p.setBrush(m_color);
    p.drawEllipse(QRectF(0.5, 0.5, 7, 7));
  }

private:
  QColor m_color;
};

QFrame *line() {
  auto *l = new QFrame;
  l->setFrameStyle(QFrame::HLine | QFrame::Sunken);
  return l;
}

/* Back or on, in the direction the text runs. */
void point(QToolButton *arrow, bool back, bool rtl) {
  const bool left = back != rtl;
  arrow->setIcon(QIcon::fromTheme(left ? QStringLiteral("go-previous") : QStringLiteral("go-next"),
                                  arrow->style()->standardIcon(left ? QStyle::SP_ArrowLeft : QStyle::SP_ArrowRight)));
}

Cell *action() {
  auto *b = new Cell;
  b->alignment = Qt::AlignLeading;
  return b;
}

} // namespace

/* ---- building ---- */

/* A button whose menu holds `content`. */
QPushButton *Month::picker(QMenu **menu, QWidget *content) {
  auto *b = new QPushButton;
  *menu = new QMenu(b);
  auto *action = new QWidgetAction(*menu);
  action->setDefaultWidget(content);
  (*menu)->addAction(action);
  b->setMenu(*menu);
  /* The keyboard starts on the current month or year. */
  connect(*menu, &QMenu::aboutToShow, content, [content] {
    QTimer::singleShot(0, content, [content] {
      const auto cells = content->findChildren<QAbstractButton *>();
      for (QAbstractButton *c : cells)
        if (auto *cell = dynamic_cast<Cell *>(c); cell && cell->on)
          cell->setFocus();
    });
  });
  return b;
}

Month::Month() {
  /* A popup: Escape and a click elsewhere close it, and that click does nothing more. */
  setWindowFlags(Qt::Popup | Qt::FramelessWindowHint);
  setAttribute(Qt::WA_NoMouseReplay);
  setFrameStyle(QFrame::StyledPanel | QFrame::Raised);
  setWindowTitle(QStringLiteral("Gahshomar Persian Calendar"));
  auto *box = new QVBoxLayout(this);
  box->setContentsMargins(12, 12, 12, 12);
  box->setSpacing(6);

  m_other = dim(new QLabel);
  m_title = new QLabel;
  m_title->setFont(scaled(m_title, 1.25, true));
  /* The two dates close together. */
  auto *dates = new QVBoxLayout;
  dates->setSpacing(0);
  dates->addWidget(m_title);
  dates->addWidget(m_other);
  box->addLayout(dates);

  /* Persian | Gregorian, Today. */
  auto *row = new QHBoxLayout;
  auto *two = new QHBoxLayout;
  two->setSpacing(0);
  m_persianButton = new QPushButton;
  m_gregorianButton = new QPushButton;
  auto *group = new QButtonGroup(this);
  for (QPushButton *b : {m_persianButton, m_gregorianButton}) {
    b->setCheckable(true);
    /* The chosen one in the selection colour: dark themes hardly mark it. */
    connect(b, &QPushButton::toggled, b, [b](bool on) {
      QPalette p;
      if (on) {
        p.setBrush(QPalette::Button, p.highlight());
        p.setBrush(QPalette::ButtonText, p.highlightedText());
      }
      b->setPalette(p);
    });
    group->addButton(b);
    two->addWidget(b, 1);
  }
  m_persianButton->setChecked(true);
  connect(m_persianButton, &QPushButton::clicked, this, [this] { setCalendar(QStringLiteral("persian")); });
  connect(m_gregorianButton, &QPushButton::clicked, this, [this] { setCalendar(QStringLiteral("gregorian")); });
  m_todayButton = new QPushButton;
  connect(m_todayButton, &QPushButton::clicked, this, [this] { askToday(true); });
  row->addLayout(two, 1);
  row->addWidget(m_todayButton);
  box->addLayout(row);

  /* Arrows, month and year. */
  auto *months = new QWidget;
  m_monthCells = new QGridLayout(months);
  m_monthButton = picker(&m_monthMenu, months);
  auto *years = new QWidget;
  auto *yearRow = new QHBoxLayout(years);
  m_yearsBack = new QToolButton;
  m_yearsOn = new QToolButton;
  m_yearCells = new QGridLayout;
  yearRow->addWidget(m_yearsBack);
  yearRow->addLayout(m_yearCells, 1);
  yearRow->addWidget(m_yearsOn);
  m_yearButton = picker(&m_yearMenu, years);
  /* Ready for the next time: a menu takes its size from what is in it before it opens. */
  connect(m_yearMenu, &QMenu::aboutToHide, this, &Month::fillYears, Qt::QueuedConnection);
  connect(m_yearsBack, &QToolButton::clicked, this, [this] { fillYearsFrom(m_yearPage - 12); });
  connect(m_yearsOn, &QToolButton::clicked, this, [this] { fillYearsFrom(m_yearPage + 12); });
  m_previous = new QToolButton;
  m_next = new QToolButton;
  connect(m_previous, &QToolButton::clicked, this, [this] { step(-1); });
  connect(m_next, &QToolButton::clicked, this, [this] { step(1); });
  row = new QHBoxLayout;
  row->addWidget(m_previous);
  row->addWidget(m_monthButton, 1);
  row->addWidget(m_yearButton, 1);
  row->addWidget(m_next);
  box->addLayout(row);

  m_days = new QGridLayout;
  m_days->setSpacing(0);
  box->addLayout(m_days);

  box->addWidget(line());
  m_comingTitle = new QLabel;
  m_comingTitle->setFont(scaled(m_comingTitle, 0.9, true));
  box->addWidget(m_comingTitle);
  m_coming = new QVBoxLayout;
  m_coming->setSpacing(8);
  box->addLayout(m_coming);

  box->addWidget(line());
  m_open = action();
  m_new = action();
  connect(m_open, &QAbstractButton::clicked, this, [this] { openApp(m_selected); });
  connect(m_new, &QAbstractButton::clicked, this, [this] { openApp(QStringLiteral("--new")); });
  box->addWidget(m_open);
  box->addWidget(m_new);

  QDBusConnection bus = QDBusConnection::sessionBus();
  bus.connect(NAME, PATH, INTERFACE, QStringLiteral("DayChanged"), this, SLOT(reload()));
  bus.connect(NAME, PATH, INTERFACE, QStringLiteral("EventsChanged"), this, SLOT(reload()));
  /* When the service ended (an update, say), asking starts it again. */
  auto *watch = new QDBusServiceWatcher(NAME, bus, QDBusServiceWatcher::WatchForUnregistration, this);
  connect(watch, &QDBusServiceWatcher::serviceUnregistered, this, [this] { QTimer::singleShot(2000, this, &Month::reload); });
  if (applets++ == 0)
    bus.registerService(APPLET);
  reload();
}

Month::~Month() {
  if (--applets == 0)
    QDBusConnection::sessionBus().unregisterService(APPLET);
}

/* ---- the service ---- */

void Month::call(const char *method, const QVariantList &args, Answer done, std::function<void(bool)> failed) {
  QDBusMessage m = QDBusMessage::createMethodCall(NAME, PATH, INTERFACE, QLatin1String(method));
  m.setArguments(args);
  auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 5000), this);
  connect(w, &QDBusPendingCallWatcher::finished, this, [done, failed](QDBusPendingCallWatcher *w) {
    w->deleteLater();
    const QDBusPendingReply<QString> reply = *w;
    if (!reply.isError()) {
      const QJsonDocument json = QJsonDocument::fromJson(reply.value().toUtf8());
      done(json.isArray() ? QJsonValue(json.array()) : QJsonValue(json.object()));
      return;
    }
    const bool refused = reply.error().type() == QDBusError::InvalidArgs;
    if (!refused)
      qWarning("Gahshomar: %s", qPrintable(reply.error().message()));
    if (failed)
      failed(refused);
  });
}

void Month::reload() {
  call("Labels", {QString()}, [this](const QJsonValue &v) {
    m_words = v.toObject();
    m_persian = m_words.value(QLatin1String("rtl")).toBool();
    const Qt::LayoutDirection direction = m_persian ? Qt::RightToLeft : Qt::LeftToRight;
    setLayoutDirection(direction);
    m_monthMenu->setLayoutDirection(direction);
    m_yearMenu->setLayoutDirection(direction);
    for (QToolButton *b : {m_previous, m_yearsBack})
      point(b, true, m_persian);
    for (QToolButton *b : {m_next, m_yearsOn})
      point(b, false, m_persian);
    m_persianButton->setText(word("persian"));
    m_gregorianButton->setText(word("gregorian"));
    m_todayButton->setText(word("today"));
    m_comingTitle->setText(word("comingUp"));
    m_open->setText(word("openApp"));
    // The mark keeps the closing dots at the end of the Persian words on an English desktop.
    m_new->setText(word("newEvent") + (m_persian ? QString(QChar(0x200f)) : QString()));
    m_previous->setAccessibleName(word("previousMonth"));
    m_next->setAccessibleName(word("nextMonth"));
    m_monthButton->setAccessibleName(word("month"));
    m_yearButton->setAccessibleName(word("year"));
    askToday(false);
  });
}

/* ---- a day ---- */

/* One number ("y", "m", "d") of the selected day in the calendar on screen. */
int Month::part(const char *name) const {
  return m_dates.value(m_calendar).toObject().value(QLatin1String(name)).toInt();
}

void Month::goToSelected() {
  m_year = part("y");
  m_monthNumber = part("m");
}

void Month::askToday(bool go) {
  m_toToday |= go;
  call("Today", {QString()}, [this](const QJsonValue &v) {
    const QJsonObject o = v.toObject();
    const QString iso = o.value(QLatin1String("iso")).toString();
    /* Asked for, a new day, or the first: the popup moves to it. */
    if (m_toToday || iso != m_today) {
      m_toToday = false;
      m_today = m_selected = iso;
      m_dates = o;
      goToSelected();
    }
    emit today(o.value(QLatin1String("text")).toString(), o.value(QLatin1String("long")).toString());
    showDay();
    refresh();
  });
}

void Month::showDay() {
  const int mine = ++m_dayCall;
  call("Day", {m_selected, QStringLiteral("persian"), QString()}, [this, mine](const QJsonValue &v) {
    if (mine != m_dayCall)
      return;
    m_dates = v.toObject();
    m_other->setText(m_dates.value(QLatin1String("other")).toString());
    m_title->setText(m_dates.value(QLatin1String("weekday")).toString() + QLatin1Char(' ') + m_dates.value(QLatin1String("long")).toString());
  });
}

/* ---- the month ---- */

void Month::refresh() {
  if (m_today.isEmpty() || m_words.isEmpty())
    return;
  const int mine = ++m_monthCall;
  call("MonthGrid", {m_calendar, m_year, QVariant::fromValue(quint8(m_monthNumber)), QString()},
    [this, mine](const QJsonValue &v) {
      if (mine == m_monthCall)
        showMonth(v.toObject());
    },
    [this, mine](bool) {
      if (mine != m_monthCall)
        return;
      /* A month past the calendar's range: stay where we were. */
      m_year = m_month.value(QLatin1String("year")).toInt();
      m_monthNumber = m_month.value(QLatin1String("month")).toInt();
      m_selectDay = 0;
    });
  call("ComingUp", {COMING_DAYS, QString()}, [this, mine](const QJsonValue &v) {
    if (mine == m_monthCall)
      showComing(v.toArray());
  });
}

void Month::showMonth(const QJsonObject &o) {
  m_month = o;
  m_year = o.value(QLatin1String("year")).toInt();
  m_monthNumber = o.value(QLatin1String("month")).toInt();
  m_monthButton->setText(o.value(QLatin1String("monthName")).toString());
  m_yearButton->setText(o.value(QLatin1String("yearLabel")).toString());

  clear(m_monthCells);
  const QJsonArray months = o.value(QLatin1String("months")).toArray();
  for (int i = 0; i < months.size(); i++) {
    auto *c = new Cell(months.at(i).toString());
    c->on = i + 1 == m_monthNumber;
    connect(c, &QAbstractButton::clicked, this, [this, i] {
      m_monthMenu->close();
      m_selectDay = part("d");
      m_monthNumber = i + 1;
      refresh();
    });
    m_monthCells->addWidget(c, i / 3, i % 3);
  }

  if (!m_yearMenu->isVisible())
    fillYears();

  const QJsonArray days = o.value(QLatin1String("days")).toArray();
  /* A picked month: the same day of it, or its last. */
  if (m_selectDay) {
    int n = 0;
    for (const QJsonValue &v : days)
      if (v[QLatin1String("inMonth")].toBool() && ++n <= m_selectDay)
        m_selected = v[QLatin1String("iso")].toString();
    m_selectDay = 0;
    showDay();
  }

  clear(m_days);
  const QJsonArray heads = o.value(QLatin1String("weekdaysNarrow")).toArray();
  for (int i = 0; i < heads.size(); i++) {
    QLabel *h = dim(new QLabel(heads.at(i).toString()));
    h->setAlignment(Qt::AlignCenter);
    m_days->addWidget(h, 0, i);
  }
  for (int i = 0; i < days.size(); i++) {
    const QJsonObject d = days.at(i).toObject();
    const QString iso = d.value(QLatin1String("iso")).toString();
    auto *c = new Cell(d.value(QLatin1String("label")).toString());
    c->setMinimumHeight(34);
    c->other = !d.value(QLatin1String("inMonth")).toBool();
    c->on = iso == m_today;
    c->picked = iso == m_selected;
    c->event = d.value(QLatin1String("events")).toInt() > 0;
    c->occasion = d.value(QLatin1String("occasions")).toInt() > 0;
    c->setAccessibleName(QStringLiteral("%1 %2, %3").arg(c->text(), o.value(QLatin1String("title")).toString(), d.value(QLatin1String("other")).toString()));
    c->setProperty("iso", iso);
    connect(c, &QAbstractButton::clicked, this, [this, iso] {
      m_toToday = false;
      m_selected = iso;
      for (int i = 0; i < m_days->count(); i++)
        if (auto *cell = dynamic_cast<Cell *>(m_days->itemAt(i)->widget())) {
          cell->picked = cell->property("iso").toString() == iso;
          cell->update();
        }
      showDay();
    });
    m_days->addWidget(c, 1 + i / 7, i % 7);
  }
  fit();
}

/* The twelve years around the one shown. */
void Month::fillYears() {
  fillYearsFrom(m_month.value(QLatin1String("year")).toInt() - 4);
}

void Month::fillYearsFrom(int first) {
  m_yearPage = first;
  clear(m_yearCells);
  for (int i = 0; i < 12; i++) {
    const int y = m_yearPage + i;
    QString text = QString::number(y);
    if (m_persian)
      for (QChar &c : text)
        c = QChar(0x06F0 + c.digitValue());
    auto *c = new Cell(text);
    c->on = y == m_month.value(QLatin1String("year")).toInt();
    connect(c, &QAbstractButton::clicked, this, [this, y] {
      m_yearMenu->close();
      m_selectDay = part("d");
      m_year = y;
      refresh();
    });
    m_yearCells->addWidget(c, i / 3, i % 3);
  }
}

/* From where the last press went, so quick presses add up. */
void Month::step(int months) {
  const int m = m_year * 12 + m_monthNumber - 1 + months;
  m_year = m / 12;
  m_monthNumber = m % 12 + 1;
  refresh();
}

void Month::setCalendar(const QString &calendar) {
  m_calendar = calendar;
  goToSelected();
  refresh();
}

/* ---- coming up ---- */

void Month::showComing(const QJsonArray &items) {
  clear(m_coming);
  for (int i = 0; i < qMin(items.size(), COMING_SHOWN); i++) {
    const QJsonObject o = items.at(i).toObject();
    auto *row = new QHBoxLayout;
    row->setSpacing(8);
    /* Names wrap; they are never cut. */
    auto *name = new QLabel(o.value(QLatin1String("title")).toString());
    name->setTextFormat(Qt::PlainText);
    name->setWordWrap(true);
    /* At the row's start whatever language the name is in. */
    name->setAlignment((m_persian ? Qt::AlignRight : Qt::AlignLeft) | Qt::AlignAbsolute | Qt::AlignVCenter);
    const QString in = o.value(QLatin1String("inText")).toString();
    auto *date = dim(new QLabel(o.value(QLatin1String("inDays")).toInt() == 0 ? in
      : o.value(QLatin1String("date")).toString() + word("separator") + in));
    row->addWidget(new Dot(o.value(QLatin1String("kind")).toString() == QLatin1String("event") ? EVENT : OCCASION));
    row->addWidget(name, 1);
    row->addWidget(date);
    m_coming->addLayout(row);
  }
  if (items.isEmpty())
    m_coming->addWidget(dim(new QLabel(word("nothingComingUp"))));
  fit();
}

/* As tall as its content at its width; the panel then places it again. New widgets count
 * from the next turn of the loop, when their layout has shown them. */
void Month::fit() {
  QTimer::singleShot(0, this, &Month::fitNow);
}

void Month::fitNow() {
  layout()->activate();
  const int w = qMax(310, layout()->totalMinimumSize().width());
  const QSize size(w, layout()->hasHeightForWidth() ? layout()->totalHeightForWidth(w) : layout()->sizeHint().height());
  if (size != this->size()) {
    setFixedSize(size);
    emit resized();
  }
}

/* ---- for the panel ---- */

void Month::reset() {
  m_calendar = QStringLiteral("persian");
  m_persianButton->setChecked(true);
  if (m_words.isEmpty())
    reload();
  else
    askToday(true);
}

void Month::openApp(const QString &what) {
  if (!QProcess::startDetached(QStringLiteral("gahshomar"), {QStringLiteral("open"), what}))
    qWarning("Gahshomar: the app could not be started");
  emit done();
}
