/* The month popup of the LXQt panel: what gahshomar-popup.c is to the GTK panels.
 * All dates and words come from the D-Bus service (`gahshomar service`). */
#pragma once

#include <QFrame>
#include <QJsonArray>
#include <QJsonObject>

#include <functional>

class QAbstractButton;
class QGridLayout;
class QLabel;
class QMenu;
class QPushButton;
class QToolButton;
class QVBoxLayout;

class Month : public QFrame {
  Q_OBJECT
public:
  Month();
  ~Month() override;
  void reset(); /* back to today, in the Persian calendar */
  void openApp(const QString &what);
  bool isPersian() const { return m_persian; }

signals:
  void today(const QString &text, const QString &longDate); /* for the panel */
  void done();                                              /* something else opened */
  void resized();

private slots:
  void reload();

private:
  using Answer = std::function<void(const QJsonValue &)>;
  void call(const char *method, const QVariantList &args, Answer done, std::function<void(bool)> failed = {});
  QString word(const char *key) const { return m_words.value(QLatin1String(key)).toString(); }
  int part(const char *name) const;
  void askToday(bool go);
  void goToSelected();
  void showDay();
  void refresh();
  void showMonth(const QJsonObject &o);
  void showComing(const QJsonArray &items);
  void step(int months);
  void setCalendar(const QString &calendar);
  QPushButton *picker(QMenu **menu, QWidget *content);
  void fillYears();
  void fillYearsFrom(int first);
  void fit();
  void fitNow();

  QJsonObject m_words, m_dates, m_month;
  QString m_today, m_selected, m_calendar = QStringLiteral("persian");
  int m_year = 0, m_monthNumber = 0;
  int m_selectDay = 0; /* after picking a month: the day to select in it, or 0 */
  int m_yearPage = 0;
  int m_monthCall = 0, m_dayCall = 0; /* the last one asked for; older answers don't count */
  bool m_persian = false;
  bool m_toToday = false; /* asked back to today; the service's answer takes us there */

  QLabel *m_caption, *m_title, *m_comingTitle;
  QPushButton *m_persianButton, *m_gregorianButton, *m_todayButton, *m_monthButton, *m_yearButton;
  QToolButton *m_previous, *m_next, *m_yearsBack, *m_yearsOn;
  QAbstractButton *m_open, *m_new;
  QMenu *m_monthMenu, *m_yearMenu;
  QGridLayout *m_monthCells, *m_yearCells, *m_days;
  QVBoxLayout *m_coming;
};
