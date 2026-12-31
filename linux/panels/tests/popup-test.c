/* The month popup, used as a person would, against the real D-Bus service:
 *   popup-test OUT_DIR NAME        (run by linux/tests/panels.sh)
 * Every step is checked in the widgets and photographed. The service's today is
 * 2026-12-18, 27 Azar 1405; the environment's TEST_LANG says which words to expect. */
#include <glib/gstdio.h>
#include <gtk/gtk.h>
#include <stdlib.h>

#include "gahshomar-popup.h"

static GtkWidget *window, *popup;
static const char *out, *run_name;
static int failures, pictures, closed;
static char *panel_text;

static void got_today(GahshomarPopup *p, const char *text, const char *long_date, gpointer data) {
  g_free(panel_text);
  panel_text = g_strdup(text);
}
static void got_done(GahshomarPopup *p, gpointer data) { closed++; }

/* The loops below look at the clock; this wakes them. */
static gboolean wake(gpointer data) { return G_SOURCE_CONTINUE; }

static void settle(int ms) {
  gint64 end = g_get_monotonic_time() + ms * 1000;
  while (g_get_monotonic_time() < end)
    gtk_main_iteration();
}

/* ---- finding and pressing ---- */

typedef struct { const char *text; GtkWidget *found; } Search;

static void look(GtkWidget *w, gpointer data) {
  Search *s = data;
  if (!gtk_widget_get_mapped(w) || s->found)
    return;
  if (GTK_IS_LABEL(w) && g_str_equal(gtk_label_get_text(GTK_LABEL(w)), s->text))
    s->found = w;
  if (GTK_IS_CONTAINER(w))
    gtk_container_forall(GTK_CONTAINER(w), look, s);
}

/* The label that shows `text`, or NULL; popovers included. */
static GtkWidget *find(const char *text) {
  Search s = {text, NULL};
  look(window, &s);
  return s.found;
}

static gboolean until(const char *text, gboolean there) {
  gint64 end = g_get_monotonic_time() + 6 * G_USEC_PER_SEC;
  while ((find(text) != NULL) != there && g_get_monotonic_time() < end)
    gtk_main_iteration();
  return (find(text) != NULL) == there;
}

static void result(const char *name, gboolean ok) {
  g_print("%s %s: %s\n", ok ? "ok:" : "FAIL", run_name, name);
  failures += !ok;
}

static void expect(const char *name, const char *text) { result(name, until(text, TRUE)); }

/* The keyboard is on the button that shows `text`. */
static void expect_focus(const char *name, const char *text) {
  GtkWidget *w = gtk_window_get_focus(GTK_WINDOW(window));
  GtkWidget *label = w && GTK_IS_BIN(w) ? gtk_bin_get_child(GTK_BIN(w)) : NULL;
  result(name, label && GTK_IS_LABEL(label) && g_str_equal(gtk_label_get_text(GTK_LABEL(label)), text));
}

static void press(const char *text) {
  GtkWidget *w = until(text, TRUE) ? find(text) : NULL;
  while (w && !GTK_IS_BUTTON(w))
    w = gtk_widget_get_parent(w);
  if (w)
    gtk_button_clicked(GTK_BUTTON(w));
  else
    result(text, FALSE);
}

static void look_name(GtkWidget *w, gpointer data) {
  Search *s = data;
  if (GTK_IS_BUTTON(w) && g_strcmp0(atk_object_get_name(gtk_widget_get_accessible(w)), s->text) == 0)
    s->found = w;
  if (GTK_IS_CONTAINER(w))
    gtk_container_forall(GTK_CONTAINER(w), look_name, s);
}

/* An icon button, by the name a screen reader says. */
static void press_named(const char *name) {
  Search s = {name, NULL};
  look_name(window, &s);
  if (s.found)
    gtk_button_clicked(GTK_BUTTON(s.found));
  else
    result(name, FALSE);
}

/* ---- pictures and cut text ---- */

static void picture(const char *what) {
  settle(400);
  GdkWindow *w = gtk_widget_get_window(window);
  int x, y;
  gdk_window_get_origin(w, &x, &y);
  g_autoptr(GdkPixbuf) p = gdk_pixbuf_get_from_window(gdk_get_default_root_window(), x, y,
                                                      gdk_window_get_width(w), gdk_window_get_height(w));
  g_autofree char *file = g_strdup_printf("%s/%s-%02d-%s.png", out, run_name, ++pictures, what);
  gdk_pixbuf_save(p, file, "png", NULL, NULL);
}

static void look_cut(GtkWidget *w, gpointer data) {
  if (!gtk_widget_get_mapped(w))
    return;
  if (GTK_IS_LABEL(w)) {
    PangoLayout *l = gtk_label_get_layout(GTK_LABEL(w));
    int lw, lh, x, y;
    pango_layout_get_pixel_size(l, &lw, &lh);
    gtk_widget_translate_coordinates(w, window, 0, 0, &x, &y);
    int width = gtk_widget_get_allocated_width(w);
    if (pango_layout_is_ellipsized(l) || lw > width || lh > gtk_widget_get_allocated_height(w) || x < 0
        || x + width > gtk_widget_get_allocated_width(window)) {
      g_print("cut: %s\n", gtk_label_get_text(GTK_LABEL(w)));
      *(gboolean *) data = FALSE;
    }
  }
  if (GTK_IS_POPOVER(w)) {
    int x, y;
    gtk_widget_translate_coordinates(w, window, 0, 0, &x, &y);
    if (x < 0 || x + gtk_widget_get_allocated_width(w) > gtk_widget_get_allocated_width(window)) {
      g_print("cut: a menu %d wide in %d\n", gtk_widget_get_allocated_width(w), gtk_widget_get_allocated_width(window));
      *(gboolean *) data = FALSE;
    }
  }
  if (GTK_IS_CONTAINER(w))
    gtk_container_forall(GTK_CONTAINER(w), look_cut, data);
}

/* Every text whole: nothing shortened with "…", nothing outside the window. */
static void expect_whole(const char *name) {
  gboolean ok = TRUE;
  settle(400);
  look_cut(window, &ok);
  result(name, ok);
}

/* What the app was started with, once it was; the note is taken away. */
static char *started(const char *note) {
  char *how = NULL;
  for (int i = 0; i < 50 && !(g_file_get_contents(note, &how, NULL, NULL) && *how); i++) {
    g_clear_pointer(&how, g_free);
    settle(100);
  }
  g_remove(note);
  return how ? g_strstrip(how) : NULL;
}

int main(int argc, char **argv) {
  gtk_init(&argc, &argv);
  if (argc < 3)
    return 2;
  out = argv[1];
  run_name = argv[2];
  const char *home = g_getenv("GAHSHOMAR_HOME");
  gboolean fa = g_strcmp0(g_getenv("TEST_LANG"), "fa") == 0;
#define W(english, persian) (fa ? persian : english)
  g_timeout_add(20, wake, NULL);
  window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
  gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
  popup = gahshomar_popup_new();
  g_signal_connect(popup, "today", G_CALLBACK(got_today), NULL);
  g_signal_connect(popup, "done", G_CALLBACK(got_done), NULL);
  gtk_container_add(GTK_CONTAINER(window), popup);
  gtk_widget_show_all(window);
  gahshomar_popup_reset(GAHSHOMAR_POPUP(popup));

  /* The longest date there is (panels.sh runs it apart): both dates of it whole. */
  if (g_strcmp0(g_getenv("GAHSHOMAR_TODAY"), "2026-05-21") == 0) {
    expect("the longest Persian date", W("Thursday 31 Ordibehesht 1405", "پنجشنبه ۳۱ اردیبهشت ۱۴۰۵"));
    expect("and its Gregorian one", W("May 21, 2026", "۲۱ مه ۲۰۲۶"));
    expect_whole("whole");
    picture("popup");
    g_print("%d problem(s) in %s\n", failures, run_name);
    return failures ? 1 : 0;
  }
  expect("opens on today", W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"));
  expect("with its Gregorian date", W("December 18, 2026", "۱۸ دسامبر ۲۰۲۶"));
  expect("on the Persian month", W("Azar", "آذر"));
  result("the panel gets the Persian date", g_strcmp0(panel_text, W("27 Azar", "۲۷ آذر")) == 0);
  expect("your event is coming up", W("Sara's birthday", "تولد سارا"));
  expect("with its date and countdown", W("28 Azar · Tomorrow", "۲۸ آذر، فردا"));
  expect("and the occasions", W("Yalda night", "شب یلدا"));
  GtkWidget *yalda = find(W("Yalda night", "شب یلدا"));
  result("laid out in the app's direction",
         yalda && gtk_widget_get_direction(yalda) == (fa ? GTK_TEXT_DIR_RTL : GTK_TEXT_DIR_LTR));
  expect_whole("long names wrap, nothing is cut");
  result("no empty space below", gtk_widget_get_allocated_height(window) < 700);
  picture("popup");

  press(W("21", "۲۱"));
  expect("a pressed day shows its Persian date", W("Saturday 21 Azar 1405", "شنبه ۲۱ آذر ۱۴۰۵"));
  expect("and its Gregorian one", W("December 12, 2026", "۱۲ دسامبر ۲۰۲۶"));
  picture("day");
  press(W("Gregorian", "میلادی"));
  expect("the switch shows the same day's Gregorian month", W("December", "دسامبر"));
  picture("gregorian");
  press_named(W("Next month", "ماه بعد"));
  press_named(W("Next month", "ماه بعد"));
  expect("quick presses add up, across the year", W("February", "فوریه"));
  expect("with the year", W("2027", "۲۰۲۷"));
  press(W("Persian", "شمسی"));
  expect("back to the Persian month of the picked day", W("Azar", "آذر"));

  press(W("Azar", "آذر"));
  expect("the month button opens the twelve months", W("Farvardin", "فروردین"));
  expect("to the last", W("Esfand", "اسفند"));
  expect_whole("month names whole");
  expect_focus("with the keyboard on the current one", W("Azar", "آذر"));
  picture("months");
  press(W("Farvardin", "فروردین"));
  expect("a picked month keeps the day of the month", W("Friday 21 Farvardin 1405", "جمعه ۲۱ فروردین ۱۴۰۵"));
  press(W("1405", "۱۴۰۵"));
  expect("the year button opens the years", W("1410", "۱۴۱۰"));
  expect_whole("years whole");
  picture("years");
  press(W("1408", "۱۴۰۸"));
  result("a picked year", until(W("1410", "۱۴۱۰"), FALSE) && until(W("1408", "۱۴۰۸"), TRUE));
  press(W("Today", "امروز"));
  expect("Today comes back", W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"));

  press(W("Open Gahshomar", "باز کردن گاه‌شمار"));
  result("opening the app closes the popup", closed == 1);
  g_autofree char *opened = g_build_filename(home, "opened", NULL);
  g_autofree char *how = started(opened);
  result("on the selected day", how && g_str_equal(how, "open 2026-12-18"));
  press(W("New Yearly Event…", "رویداد سالانهٔ تازه…"));
  g_autofree char *new_event = started(opened);
  result("the other button opens the app on a new event", closed == 2 && new_event && g_str_equal(new_event, "open --new"));

  /* The app's settings change: the words, digits and direction follow. */
  g_autofree char *prefs = g_build_filename(home, "prefs.json", NULL);
  g_file_set_contents(prefs, fa ? "{\"lang\":\"en\"}" : "{\"lang\":\"fa\"}", -1, NULL);
  expect("a changed language shows at once", W("جمعه ۲۷ آذر ۱۴۰۵", "Friday 27 Azar 1405"));
  picture("other-language");

  /* The service hangs: what is pressed meanwhile happens once it answers again. */
  g_autofree char *freeze = g_strdup_printf("kill -STOP $(cat '%s/service.pid')", home);
  g_autofree char *thaw = g_strdup_printf("kill -CONT $(cat '%s/service.pid')", home);
  g_file_set_contents(prefs, fa ? "{\"lang\":\"fa\"}" : "{\"lang\":\"en\"}", -1, NULL);
  expect("and back", W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"));
  result("the service hangs", system(freeze) == 0);
  gahshomar_popup_reset(GAHSHOMAR_POPUP(popup));
  settle(300);
  press(W("21", "۲۱"));
  settle(300);
  result("and goes on", system(thaw) == 0);
  expect("a day pressed meanwhile is shown", W("Saturday 21 Azar 1405", "شنبه ۲۱ آذر ۱۴۰۵"));
  press(W("Today", "امروز"));
  expect("and Today still works", W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"));

  /* The service ends (an update, say): it is started again. */
  g_autofree char *stop = g_strdup_printf("%s/stop-service", home);
  result("stopping the service", system(stop) == 0);
  gahshomar_popup_reset(GAHSHOMAR_POPUP(popup));
  press(W("21", "۲۱")); /* before it is back */
  expect("a stopped service is started again", W("Saturday 21 Azar 1405", "شنبه ۲۱ آذر ۱۴۰۵"));
  press(W("Today", "امروز"));
  expect("and all goes on", W("Friday 27 Azar 1405", "جمعه ۲۷ آذر ۱۴۰۵"));

  gtk_widget_destroy(window);
  settle(200);
  g_print("%d problem(s) in %s\n", failures, run_name);
  return failures ? 1 : 0;
}
