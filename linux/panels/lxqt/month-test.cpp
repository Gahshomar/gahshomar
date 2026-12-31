/* LXQt's month popup, used as a person would, against the real D-Bus service:
 *   month-test OUT_DIR NAME        (run by linux/tests/panels.sh)
 * The steps are those of ../tests/popup-test.c. The service's today is 2026-12-18,
 * 27 Azar 1405; TEST_LANG says which words to expect. */
#include <QAbstractButton>
#include <QApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QLabel>
#include <QScreen>
#include <QTest>
#include <QToolButton>

#include <cstdio>

#include "month.h"

static QString out, name;
static int failures, pictures;
static bool fa;
static QString W(const char *en, const char *persian) { return QString::fromUtf8(fa ? persian : en); }

static void result(const char *what, bool ok) {
  std::printf("%s %s: %s\n", ok ? "ok:" : "FAIL", qPrintable(name), what);
  failures += !ok;
}

static QString textOf(const QWidget *w) {
  if (auto *l = qobject_cast<const QLabel *>(w))
    return l->text();
  if (auto *b = qobject_cast<const QAbstractButton *>(w))
    return b->text();
  return {};
}

/* The widget on screen with this text, menus included. */
static QWidget *find(const QString &text) {
  const auto all = QApplication::allWidgets();
  QWidget *found = nullptr;
  for (QWidget *w : all)
    if (w->isVisible() && textOf(w) == text && (!found || w->window() == QApplication::activePopupWidget()))
      found = w;
  return found;
}

static bool until(const QString &text, bool there = true) {
  return QTest::qWaitFor([&] { return (find(text) != nullptr) == there; }, 6000);
}
static void expect(const char *what, const QString &text) { result(what, until(text)); }

static void press(const QString &text) {
  if (auto *b = until(text) ? qobject_cast<QAbstractButton *>(find(text)) : nullptr)
    b->click();
  else
    result(qPrintable(text), false);
}
static void pressNamed(const QString &label) {
  const auto all = QApplication::allWidgets();
  for (QWidget *w : all)
    if (auto *b = qobject_cast<QAbstractButton *>(w); b && b->accessibleName() == label)
      return b->click();
  result(qPrintable(label), false);
}
/* A menu runs a loop of its own, so it is opened from a timer. */
static void openMenu(const QString &text) {
  if (!until(text))
    return result(qPrintable(text), false);
  auto *b = qobject_cast<QAbstractButton *>(find(text));
  QMetaObject::invokeMethod(b, [b] { b->click(); }, Qt::QueuedConnection);
}

static void picture(const char *what) {
  QTest::qWait(300);
  const QString file = QStringLiteral("%1/%2-%3-%4.png").arg(out, name).arg(++pictures, 2, 10, QLatin1Char('0')).arg(QLatin1String(what));
  QApplication::primaryScreen()->grabWindow(0).save(file);
}

/* Every text on screen has the room it needs, in its widget and in its window. */
static void whole(const char *what) {
  QTest::qWait(100);
  bool ok = true;
  const auto all = QApplication::allWidgets();
  for (QWidget *w : all) {
    if (!w->isVisible() || textOf(w).isEmpty())
      continue;
    const QSize need = w->hasHeightForWidth() ? QSize(w->minimumSizeHint().width(), w->heightForWidth(w->width())) : w->minimumSizeHint();
    const QRect place(w->mapTo(w->window(), QPoint()), w->size());
    if (w->width() < need.width() || w->height() < need.height() || !w->window()->rect().contains(place)) {
      std::printf("cut: %s: %s\n", qPrintable(name), qPrintable(textOf(w)));
      ok = false;
    }
  }
  result(what, ok);
}

static QString opened() {
  QFile f(qEnvironmentVariable("GAHSHOMAR_HOME") + QStringLiteral("/opened"));
  QString text;
  (void) QTest::qWaitFor([&] {
    if (f.open(QIODevice::ReadOnly)) {
      text = QString::fromUtf8(f.readAll()).trimmed();
      f.close();
    }
    return !text.isEmpty();
  }, 5000);
  f.remove();
  return text;
}

static void setLanguage(const char *lang) {
  QFile f(qEnvironmentVariable("GAHSHOMAR_HOME") + QStringLiteral("/prefs.json"));
  if (f.open(QIODevice::WriteOnly))
    f.write(QByteArray("{\"lang\":\"") + lang + "\"}");
}

static bool run(const QString &command) {
  return std::system(qPrintable(command)) == 0;
}

int main(int argc, char **argv) {
  QApplication app(argc, argv);
  QApplication::setStyle(QStringLiteral("Fusion"));
  out = QString::fromLocal8Bit(argv[1]);
  name = QString::fromLocal8Bit(argv[2]);
  fa = qgetenv("TEST_LANG") == "fa";
  if (name.contains(QLatin1String("dark"))) {
    QPalette p(QColor(0x31, 0x36, 0x3b));
    p.setColor(QPalette::Highlight, QColor(0x3d, 0xae, 0xe9));
    QApplication::setPalette(p);
  }
  const QString home = qEnvironmentVariable("GAHSHOMAR_HOME");
  const QString TODAY = W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"), DAY21 = W("Saturday 21 Azar 1405", "شنبه ۲۱ آذر ۱۴۰۵");
  int closed = 0;
  QString panel;
  Month month;
  QObject::connect(&month, &Month::done, [&] { closed++; });
  QObject::connect(&month, &Month::today, [&](const QString &text) { panel = text; });
  month.setWindowFlags(Qt::Window | Qt::FramelessWindowHint); /* no other window may take it away */
  month.move(0, 0);
  month.reset();
  month.show();

  /* The longest date there is (panels.sh runs it apart): both dates of it whole. */
  if (qgetenv("GAHSHOMAR_TODAY") == "2026-05-21") {
    expect("the longest Persian date", W("Thursday 31 Ordibehesht 1405", "پنجشنبه ۳۱ اردیبهشت ۱۴۰۵"));
    expect("and its Gregorian one", W("May 21, 2026", "۲۱ مه ۲۰۲۶"));
    whole("whole");
    picture("popup");
    std::printf("%d problem(s) in %s\n", failures, qPrintable(name));
    return failures ? 1 : 0;
  }
  expect("opens on today", TODAY);
  expect("with its Gregorian date", W("December 18, 2026", "۱۸ دسامبر ۲۰۲۶"));
  expect("on the Persian month", W("Azar", "آذر"));
  result("the panel gets the Persian date", panel == W("27 Azar", "۲۷ آذر"));
  expect("your event is coming up", W("Sara's birthday", "تولد سارا"));
  expect("with its date and countdown", W("28 Azar · Tomorrow", "۲۸ آذر، فردا"));
  expect("and the occasions", W("Yalda night", "شب یلدا"));
  result("laid out in the app's direction", month.isRightToLeft() == fa);
  whole("long names wrap, nothing is cut");
  result("no empty space below", month.height() < 700);
  picture("popup");

  press(W("21", "۲۱"));
  expect("a pressed day shows its Persian date", DAY21);
  expect("and its Gregorian one", W("December 12, 2026", "۱۲ دسامبر ۲۰۲۶"));
  picture("day");
  press(W("Gregorian", "میلادی"));
  expect("the switch shows the same day's Gregorian month", W("December", "دسامبر"));
  picture("gregorian");
  pressNamed(W("Next month", "ماه بعد"));
  pressNamed(W("Next month", "ماه بعد"));
  expect("quick presses add up, across the year", W("February", "فوریه"));
  expect("with the year", W("2027", "۲۰۲۷"));
  press(W("Persian", "شمسی"));
  expect("back to the Persian month of the picked day", W("Azar", "آذر"));

  openMenu(W("Azar", "آذر"));
  expect("the month button opens the twelve months", W("Farvardin", "فروردین"));
  expect("to the last", W("Esfand", "اسفند"));
  whole("month names whole");
  result("with the keyboard on the current one", QTest::qWaitFor([] { return QApplication::focusWidget() && textOf(QApplication::focusWidget()) == W("Azar", "آذر"); }, 2000));
  picture("months");
  press(W("Farvardin", "فروردین"));
  expect("a picked month keeps the day of the month", W("Friday 21 Farvardin 1405", "جمعه ۲۱ فروردین ۱۴۰۵"));
  openMenu(W("1405", "۱۴۰۵"));
  expect("the year button opens the years", W("1410", "۱۴۱۰"));
  whole("years whole");
  picture("years");
  const auto arrows = QApplication::activePopupWidget()->findChildren<QToolButton *>();
  if (arrows.size() == 2)
    arrows.last()->click();
  expect("the next twelve years", W("1420", "۱۴۲۰"));
  if (arrows.size() == 2)
    arrows.first()->click();
  press(W("1408", "۱۴۰۸"));
  result("a picked year", until(W("1410", "۱۴۱۰"), false) && until(W("1408", "۱۴۰۸")));
  press(W("Today", "امروز"));
  expect("Today comes back", TODAY);

  press(W("Open Gahshomar", "باز کردن گاه‌شمار"));
  result("opening the app closes the popup", closed == 1);
  result("on the selected day", opened() == QLatin1String("open 2026-12-18"));
  press(W("New Yearly Event…", "رویداد سالانهٔ تازه…\u200f"));
  result("the other button opens the app on a new event", closed == 2 && opened() == QLatin1String("open --new"));

  /* The app's settings change: the words, digits and direction follow. */
  setLanguage(fa ? "en" : "fa");
  expect("a changed language shows at once", W("جمعه ۲۷ آذر ۱۴۰۵", "Friday 27 Azar 1405"));
  picture("other-language");
  setLanguage(fa ? "fa" : "en");
  expect("and back", TODAY);

  /* The service hangs: what is pressed meanwhile happens once it answers again. */
  result("the service hangs", run(QStringLiteral("kill -STOP $(cat '%1/service.pid')").arg(home)));
  month.reset();
  QTest::qWait(300);
  press(W("21", "۲۱"));
  QTest::qWait(300);
  result("and goes on", run(QStringLiteral("kill -CONT $(cat '%1/service.pid')").arg(home)));
  expect("a day pressed meanwhile is shown", DAY21);
  press(W("Today", "امروز"));
  expect("and Today still works", TODAY);

  /* The service ends (an update, say): it is started again. */
  result("stopping the service", run(home + QStringLiteral("/stop-service")));
  month.reset();
  press(W("21", "۲۱")); /* before it is back */
  expect("a stopped service is started again", DAY21);
  press(W("Today", "امروز"));
  expect("and all goes on", TODAY);

  std::printf("%d problem(s) in %s\n", failures, qPrintable(name));
  return failures ? 1 : 0;
}
