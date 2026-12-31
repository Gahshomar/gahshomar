#include "gahshomar-popup.h"

#include <json-glib/json-glib.h>

#define BUS_NAME "org.gahshomar.Gahshomar.Service"
#define OBJECT_PATH "/org/gahshomar/Gahshomar/Service"
#define INTERFACE "org.gahshomar.Gahshomar.Service1"
/* Owned while a panel shows the date: the tray icon steps aside (linux/cli/src/tray.rs). */
#define APPLET_NAME "org.gahshomar.Gahshomar.Applet"
#define COMING_DAYS 60
#define COMING_SHOWN 3

struct _GahshomarPopup {
  GtkBox parent;
  GDBusConnection *bus;
  GCancellable *cancel;    /* the popup's life */
  GCancellable *month_call; /* the month being fetched */
  GCancellable *day_call;
  guint watch, signals, retry;

  JsonObject *labels;
  JsonObject *dates; /* the selected day in both calendars: {persian: {y, m, d}, gregorian: ...} */
  char *today;    /* ISO */
  char *selected; /* ISO; the day in the header */
  const char *calendar;
  int year, month;
  int shown_year, shown_month; /* the last month that could be shown */
  int select_day; /* after picking a month: the day to select in it, or 0 */
  int year_page;
  gboolean persian, updating;
  gboolean to_today; /* asked back to today; the service's answer takes us there */

  GtkWidget *title, *other;
  GtkWidget *cal_persian, *cal_gregorian, *today_button;
  GtkWidget *prev, *next, *month_button, *year_button, *month_label, *year_label;
  GtkWidget *month_popover, *month_grid, *year_popover, *year_grid, *year_prev, *year_next;
  GtkWidget *grid;
  GtkWidget *coming_title, *coming;
  GtkWidget *open_label, *new_label;
};

G_DEFINE_TYPE(GahshomarPopup, gahshomar_popup, GTK_TYPE_BOX)

/* A panel may hold more than one; they share the process and the name. */
static guint applets, applet_name;

enum { TODAY, DONE, N_SIGNALS };
static guint popup_signals[N_SIGNALS];

/* Stock widgets in the theme's own colours; only the two dot colours are ours,
 * the same event and occasion marks as on every platform. */
static const char CSS[] =
  ".gahshomar-title { font-size: 1.25em; font-weight: bold; }"
  ".gahshomar-small { font-size: 0.9em; }"
  /* Not every theme greys these (MATE's dark one doesn't). */
  ".gahshomar-small.dim-label { color: inherit; opacity: 0.6; }"
  ".gahshomar-heading { font-weight: bold; }"
  ".gahshomar-cell { padding: 6px 2px; }"
  ".gahshomar-day { padding: 0; min-width: 34px; min-height: 34px; }"
  ".gahshomar-day.gahshomar-other { opacity: 0.5; }"
  ".gahshomar-day.gahshomar-today, .gahshomar-cell.gahshomar-on {"
  "  background: @theme_selected_bg_color; color: @theme_selected_fg_color; font-weight: bold; }"
  ".gahshomar-day.gahshomar-selected { box-shadow: inset 0 0 0 2px @theme_selected_bg_color; }"
  ".gahshomar-dot { min-width: 5px; min-height: 5px; border-radius: 3px; }"
  ".gahshomar-dot.gahshomar-large { min-width: 7px; min-height: 7px; border-radius: 4px; }"
  ".gahshomar-event { background: #e66100; }"
  ".gahshomar-occasion { background: #9141ac; }";

/* ---- small helpers ---- */

void gahshomar_label_set_language(GtkLabel *label, gboolean persian) {
  /* Without it Pango draws the Persian 4 and 6 in their Arabic shape. */
  PangoAttrList *attrs = pango_attr_list_new();
  pango_attr_list_insert(attrs, pango_attr_language_new(pango_language_from_string(persian ? "fa" : "en")));
  gtk_label_set_attributes(label, attrs);
  pango_attr_list_unref(attrs);
}

/* Direction and language for a whole tree: GTK sets a direction on one widget only. */
static void set_language(GtkWidget *w, gpointer data) {
  GahshomarPopup *self = data;
  gtk_widget_set_direction(w, self->persian ? GTK_TEXT_DIR_RTL : GTK_TEXT_DIR_LTR);
  if (GTK_IS_LABEL(w))
    gahshomar_label_set_language(GTK_LABEL(w), self->persian);
  if (GTK_IS_CONTAINER(w))
    gtk_container_forall(GTK_CONTAINER(w), set_language, self);
}

static GtkWidget *add_class(GtkWidget *w, const char *name) {
  gtk_style_context_add_class(gtk_widget_get_style_context(w), name);
  return w;
}

static void set_name(GtkWidget *w, const char *name) {
  atk_object_set_name(gtk_widget_get_accessible(w), name);
}

static void clear(GtkWidget *container) {
  gtk_container_foreach(GTK_CONTAINER(container), (GtkCallback) gtk_widget_destroy, NULL);
  g_object_set_data(G_OBJECT(container), "on", NULL);
}

/* A number in the language's digits. */
static char *digits(GahshomarPopup *self, int n) {
  g_autofree char *latin = g_strdup_printf("%d", n);
  if (!self->persian)
    return g_steal_pointer(&latin);
  GString *s = g_string_new(NULL);
  for (const char *c = latin; *c; c++)
    g_string_append_unichar(s, 0x06F0 + (*c - '0'));
  return g_string_free(s, FALSE);
}

static const char *word(GahshomarPopup *self, const char *key) {
  return self->labels ? json_object_get_string_member_with_default(self->labels, key, "") : "";
}

static JsonNode *answer(GObject *bus, GAsyncResult *result, GError **error) {
  g_autoptr(GVariant) v = g_dbus_connection_call_finish(G_DBUS_CONNECTION(bus), result, error);
  if (!v)
    return NULL;
  const char *text;
  g_variant_get(v, "(&s)", &text);
  return json_from_string(text, error);
}

static void call(GahshomarPopup *self, const char *method, GVariant *args, GCancellable *cancel, GAsyncReadyCallback done) {
  if (!self->bus) {
    g_variant_unref(g_variant_ref_sink(args));
    return;
  }
  g_dbus_connection_call(self->bus, BUS_NAME, OBJECT_PATH, INTERFACE, method, args, G_VARIANT_TYPE("(s)"),
                         G_DBUS_CALL_FLAGS_NONE, 5000, cancel, done, self);
}

/* A new cancellable in place of the last one, whose call no longer matters. */
static GCancellable *restart(GCancellable **c) {
  if (*c)
    g_cancellable_cancel(*c);
  g_clear_object(c);
  *c = g_cancellable_new();
  return *c;
}

/* ---- the header: a day ---- */

static void set_dates(GahshomarPopup *self, JsonObject *day) {
  g_clear_pointer(&self->dates, json_object_unref);
  self->dates = json_object_ref(day);
}

/* One number ("y", "m", "d") of the selected day in the calendar on screen. */
static int selected_part(GahshomarPopup *self, const char *part) {
  return self->dates ? json_object_get_int_member(json_object_get_object_member(self->dates, self->calendar), part) : 0;
}

/* The month of the selected day, in the calendar on screen. */
static void go_to_selected(GahshomarPopup *self) {
  self->year = selected_part(self, "y");
  self->month = selected_part(self, "m");
}

static void got_day(GObject *bus, GAsyncResult *result, gpointer data) {
  g_autoptr(GError) error = NULL;
  g_autoptr(JsonNode) node = answer(bus, result, &error);
  if (!node) {
    if (!g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
      g_warning("Gahshomar: %s", error->message);
    return;
  }
  GahshomarPopup *self = data;
  JsonObject *o = json_node_get_object(node);
  set_dates(self, o);
  gtk_label_set_text(GTK_LABEL(self->other), json_object_get_string_member(o, "other"));
  g_autofree char *title = g_strdup_printf("%s %s", json_object_get_string_member(o, "weekday"), json_object_get_string_member(o, "long"));
  gtk_label_set_text(GTK_LABEL(self->title), title);
}

static void show_day(GahshomarPopup *self) {
  if (self->selected)
    call(self, "Day", g_variant_new("(sss)", self->selected, "persian", ""), restart(&self->day_call), got_day);
}

/* ---- the month ---- */

static void refresh(GahshomarPopup *self);

static void day_clicked(GtkButton *button, GahshomarPopup *self) {
  self->to_today = FALSE;
  g_free(self->selected);
  self->selected = g_strdup(g_object_get_data(G_OBJECT(button), "iso"));
  GList *cells = gtk_container_get_children(GTK_CONTAINER(self->grid));
  for (GList *l = cells; l; l = l->next) {
    const char *iso = g_object_get_data(l->data, "iso");
    GtkStyleContext *c = gtk_widget_get_style_context(l->data);
    if (iso && g_str_equal(iso, self->selected) && g_strcmp0(iso, self->today) != 0)
      gtk_style_context_add_class(c, "gahshomar-selected");
    else
      gtk_style_context_remove_class(c, "gahshomar-selected");
  }
  g_list_free(cells);
  show_day(self);
}

static GtkWidget *dot(const char *kind) {
  GtkWidget *d = add_class(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0), "gahshomar-dot");
  add_class(d, kind);
  gtk_widget_set_valign(d, GTK_ALIGN_CENTER);
  return d;
}

/* The twelve cells of the month and year pickers; `pick` gets the cell's "n". */
static void fill_picker(GahshomarPopup *self, GtkWidget *grid, int i, const char *text, int n, gboolean on, GCallback pick) {
  GtkWidget *b = add_class(gtk_button_new_with_label(text), "gahshomar-cell");
  gtk_button_set_relief(GTK_BUTTON(b), GTK_RELIEF_NONE);
  if (on)
    g_object_set_data(G_OBJECT(grid), "on", add_class(b, "gahshomar-on"));
  g_object_set_data(G_OBJECT(b), "n", GINT_TO_POINTER(n));
  g_signal_connect(b, "clicked", pick, self);
  gtk_grid_attach(GTK_GRID(grid), b, i % 3, i / 3, 1, 1);
}

/* A picker opens with the keyboard on its current cell; GTK alone takes the last one. */
static void picker_shown(GtkWidget *popover, GtkWidget *grid) {
  GtkWidget *on = g_object_get_data(G_OBJECT(grid), "on");
  if (on)
    gtk_widget_grab_focus(on);
}

static void month_picked(GtkButton *button, GahshomarPopup *self) {
  self->select_day = selected_part(self, "d");
  self->month = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(button), "n"));
  gtk_popover_popdown(GTK_POPOVER(self->month_popover));
  refresh(self);
}

static void year_picked(GtkButton *button, GahshomarPopup *self) {
  self->select_day = selected_part(self, "d");
  self->year = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(button), "n"));
  gtk_popover_popdown(GTK_POPOVER(self->year_popover));
  refresh(self);
}

static void fill_years(GahshomarPopup *self) {
  clear(self->year_grid);
  for (int i = 0; i < 12; i++) {
    int y = self->year_page + i;
    g_autofree char *text = digits(self, y);
    fill_picker(self, self->year_grid, i, text, y, y == self->shown_year, G_CALLBACK(year_picked));
  }
  set_language(self->year_grid, self);
  gtk_widget_show_all(self->year_grid);
}

static void year_page(GtkButton *button, GahshomarPopup *self) {
  self->year_page += GTK_WIDGET(button) == self->year_prev ? -12 : 12;
  fill_years(self);
}

static void year_open(GtkToggleButton *button, GahshomarPopup *self) {
  if (!gtk_toggle_button_get_active(button))
    return;
  self->year_page = self->shown_year - 4;
  fill_years(self);
  picker_shown(self->year_popover, self->year_grid);
}

static void show_month(GahshomarPopup *self, JsonObject *o) {
  self->year = self->shown_year = json_object_get_int_member(o, "year");
  self->month = self->shown_month = json_object_get_int_member(o, "month");
  gtk_label_set_text(GTK_LABEL(self->month_label), json_object_get_string_member(o, "monthName"));
  gtk_label_set_text(GTK_LABEL(self->year_label), json_object_get_string_member(o, "yearLabel"));

  clear(self->month_grid);
  JsonArray *months = json_object_get_array_member(o, "months");
  for (int i = 0; i < 12; i++)
    fill_picker(self, self->month_grid, i, json_array_get_string_element(months, i), i + 1, i + 1 == self->month, G_CALLBACK(month_picked));
  set_language(self->month_grid, self);
  gtk_widget_show_all(self->month_grid);

  clear(self->grid);
  JsonArray *heads = json_object_get_array_member(o, "weekdaysNarrow");
  for (int i = 0; i < 7; i++) {
    GtkWidget *h = add_class(gtk_label_new(json_array_get_string_element(heads, i)), "dim-label");
    add_class(h, "gahshomar-small");
    gtk_grid_attach(GTK_GRID(self->grid), h, i, 0, 1, 1);
  }
  JsonArray *days = json_object_get_array_member(o, "days");
  guint n = json_array_get_length(days);
  /* A picked month: the same day of it, or its last. */
  if (self->select_day) {
    int in_month = 0;
    for (guint i = 0; i < n; i++) {
      JsonObject *d = json_array_get_object_element(days, i);
      if (!json_object_get_boolean_member(d, "inMonth"))
        continue;
      if (++in_month <= self->select_day) {
        g_free(self->selected);
        self->selected = g_strdup(json_object_get_string_member(d, "iso"));
      }
    }
    self->select_day = 0;
    show_day(self);
  }
  for (guint i = 0; i < n; i++) {
    JsonObject *d = json_array_get_object_element(days, i);
    const char *iso = json_object_get_string_member(d, "iso");
    GtkWidget *b = add_class(gtk_button_new(), "gahshomar-day");
    gtk_button_set_relief(GTK_BUTTON(b), GTK_RELIEF_NONE);
    gtk_widget_set_halign(b, GTK_ALIGN_CENTER);
    GtkWidget *dots = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2);
    gtk_widget_set_halign(dots, GTK_ALIGN_CENTER);
    gtk_widget_set_valign(dots, GTK_ALIGN_END);
    gtk_widget_set_margin_bottom(dots, 2);
    if (json_object_get_int_member(d, "events"))
      gtk_container_add(GTK_CONTAINER(dots), dot("gahshomar-event"));
    if (json_object_get_int_member(d, "occasions"))
      gtk_container_add(GTK_CONTAINER(dots), dot("gahshomar-occasion"));
    /* The dots lie over the button's foot, so the number stays in the middle. */
    GtkWidget *over = gtk_overlay_new();
    gtk_container_add(GTK_CONTAINER(over), gtk_label_new(json_object_get_string_member(d, "label")));
    gtk_overlay_add_overlay(GTK_OVERLAY(over), dots);
    gtk_container_add(GTK_CONTAINER(b), over);
    if (!json_object_get_boolean_member(d, "inMonth"))
      add_class(b, "gahshomar-other");
    if (g_strcmp0(iso, self->today) == 0)
      add_class(b, "gahshomar-today");
    else if (g_strcmp0(iso, self->selected) == 0)
      add_class(b, "gahshomar-selected");
    g_autofree char *name = g_strdup_printf("%s %s, %s", json_object_get_string_member(d, "label"),
                                            json_object_get_string_member(o, "title"), json_object_get_string_member(d, "other"));
    set_name(b, name);
    g_object_set_data_full(G_OBJECT(b), "iso", g_strdup(iso), g_free);
    g_signal_connect(b, "clicked", G_CALLBACK(day_clicked), self);
    gtk_grid_attach(GTK_GRID(self->grid), b, i % 7, 1 + i / 7, 1, 1);
  }
  set_language(self->grid, self);
  gtk_widget_show_all(self->grid);
}

static void got_month(GObject *bus, GAsyncResult *result, gpointer data) {
  g_autoptr(GError) error = NULL;
  g_autoptr(JsonNode) node = answer(bus, result, &error);
  if (node) {
    show_month(data, json_node_get_object(node));
    return;
  }
  if (g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
    return;
  /* A month past the calendar's range: stay where we were. */
  GahshomarPopup *self = data;
  self->year = self->shown_year;
  self->month = self->shown_month;
  self->select_day = 0;
  if (!g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS))
    g_warning("Gahshomar: %s", error->message);
}

/* ---- coming up ---- */

static void got_coming(GObject *bus, GAsyncResult *result, gpointer data) {
  g_autoptr(GError) error = NULL;
  g_autoptr(JsonNode) node = answer(bus, result, &error);
  if (!node) {
    if (!g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
      g_warning("Gahshomar: %s", error->message);
    return;
  }
  GahshomarPopup *self = data;
  clear(self->coming);
  JsonArray *items = json_node_get_array(node);
  guint n = MIN(json_array_get_length(items), COMING_SHOWN);
  for (guint i = 0; i < n; i++) {
    JsonObject *o = json_array_get_object_element(items, i);
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *mark = dot(g_str_equal(json_object_get_string_member(o, "kind"), "event") ? "gahshomar-event" : "gahshomar-occasion");
    add_class(mark, "gahshomar-large");
    /* Names wrap; they are never cut. */
    GtkWidget *name = gtk_label_new(json_object_get_string_member(o, "title"));
    gtk_label_set_line_wrap(GTK_LABEL(name), TRUE);
    gtk_label_set_line_wrap_mode(GTK_LABEL(name), PANGO_WRAP_WORD_CHAR);
    gtk_label_set_width_chars(GTK_LABEL(name), 16);
    gtk_label_set_max_width_chars(GTK_LABEL(name), 16);
    gtk_label_set_xalign(GTK_LABEL(name), 0);
    gtk_widget_set_hexpand(name, TRUE);
    g_autofree char *when = json_object_get_int_member(o, "inDays") == 0
      ? g_strdup(json_object_get_string_member(o, "inText"))
      : g_strconcat(json_object_get_string_member(o, "date"), word(self, "separator"), json_object_get_string_member(o, "inText"), NULL);
    GtkWidget *date = add_class(gtk_label_new(when), "dim-label");
    add_class(date, "gahshomar-small");
    gtk_box_pack_start(GTK_BOX(row), mark, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(row), name, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(row), date, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(self->coming), row);
  }
  if (n == 0) {
    GtkWidget *none = add_class(gtk_label_new(word(self, "nothingComingUp")), "dim-label");
    gtk_label_set_xalign(GTK_LABEL(none), 0);
    gtk_container_add(GTK_CONTAINER(self->coming), none);
  }
  set_language(self->coming, self);
  gtk_widget_show_all(self->coming);
}

static void refresh(GahshomarPopup *self) {
  if (!self->today || !self->labels)
    return;
  GCancellable *c = restart(&self->month_call);
  call(self, "MonthGrid", g_variant_new("(siys)", self->calendar, self->year, (guchar) self->month, ""), c, got_month);
  call(self, "ComingUp", g_variant_new("(us)", COMING_DAYS, ""), c, got_coming);
}

/* ---- today and the words ---- */

static void got_today(GObject *bus, GAsyncResult *result, gpointer data) {
  g_autoptr(GError) error = NULL;
  g_autoptr(JsonNode) node = answer(bus, result, &error);
  if (!node) {
    if (!g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
      g_warning("Gahshomar: %s", error->message);
    return;
  }
  GahshomarPopup *self = data;
  JsonObject *o = json_node_get_object(node);
  const char *iso = json_object_get_string_member(o, "iso");
  /* Asked for, a new day, or the first: the popup moves to it. */
  if (self->to_today || g_strcmp0(iso, self->today) != 0) {
    self->to_today = FALSE;
    g_free(self->today);
    self->today = g_strdup(iso);
    g_free(self->selected);
    self->selected = g_strdup(iso);
    set_dates(self, o);
    go_to_selected(self);
  }
  g_signal_emit(self, popup_signals[TODAY], 0, json_object_get_string_member(o, "text"), json_object_get_string_member(o, "long"));
  show_day(self);
  refresh(self);
}

static void got_labels(GObject *bus, GAsyncResult *result, gpointer data) {
  g_autoptr(GError) error = NULL;
  g_autoptr(JsonNode) node = answer(bus, result, &error);
  if (!node) {
    if (!g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
      g_warning("Gahshomar: %s", error->message);
    return;
  }
  GahshomarPopup *self = data;
  g_clear_pointer(&self->labels, json_object_unref);
  self->labels = json_node_dup_object(node);
  self->persian = json_object_get_boolean_member(self->labels, "rtl");
  gtk_button_set_label(GTK_BUTTON(self->cal_persian), word(self, "persian"));
  gtk_button_set_label(GTK_BUTTON(self->cal_gregorian), word(self, "gregorian"));
  gtk_button_set_label(GTK_BUTTON(self->today_button), word(self, "today"));
  gtk_label_set_text(GTK_LABEL(self->coming_title), word(self, "comingUp"));
  gtk_label_set_text(GTK_LABEL(self->open_label), word(self, "openApp"));
  gtk_label_set_text(GTK_LABEL(self->new_label), word(self, "newEvent"));
  set_name(self->prev, word(self, "previousMonth"));
  set_name(self->next, word(self, "nextMonth"));
  set_name(self->month_button, word(self, "month"));
  set_name(self->year_button, word(self, "year"));
  set_language(GTK_WIDGET(self), self);
  set_language(self->month_popover, self);
  set_language(self->year_popover, self);
  call(self, "Today", g_variant_new("(s)", ""), self->cancel, got_today);
}

static void reload(GahshomarPopup *self) {
  call(self, "Labels", g_variant_new("(s)", ""), self->cancel, got_labels);
}

static void on_signal(GDBusConnection *bus, const char *sender, const char *path, const char *interface,
                      const char *name, GVariant *args, gpointer data) {
  if (g_str_equal(name, "DayChanged") || g_str_equal(name, "EventsChanged"))
    reload(data);
}

static gboolean retry(gpointer data) {
  GahshomarPopup *self = data;
  self->retry = 0;
  reload(self);
  return G_SOURCE_REMOVE;
}

static void name_appeared(GDBusConnection *bus, const char *name, const char *owner, gpointer data) {
  reload(data);
}

/* The service is not running, or it ended (an update, say): asking starts it again. */
static void name_vanished(GDBusConnection *bus, const char *name, gpointer data) {
  GahshomarPopup *self = data;
  if (bus && !self->retry)
    self->retry = g_timeout_add_seconds(2, retry, self);
}

/* ---- the controls ---- */

static void calendar_toggled(GtkToggleButton *button, GahshomarPopup *self) {
  if (self->updating || !gtk_toggle_button_get_active(button) || !self->dates)
    return;
  self->calendar = GTK_WIDGET(button) == self->cal_persian ? "persian" : "gregorian";
  go_to_selected(self);
  refresh(self);
}

/* Today, in the calendar on screen. */
static void today_clicked(GtkButton *button, GahshomarPopup *self) {
  self->to_today = TRUE;
  call(self, "Today", g_variant_new("(s)", ""), self->cancel, got_today);
}

static void step(GtkButton *button, GahshomarPopup *self) {
  if (!self->shown_month)
    return;
  /* From where the last press went, so quick presses add up. */
  int m = self->year * 12 + self->month - 1 + (GTK_WIDGET(button) == self->prev ? -1 : 1);
  self->year = m / 12;
  self->month = m % 12 + 1;
  refresh(self);
}

void gahshomar_popup_open_app(GahshomarPopup *self, const char *what) {
  g_autoptr(GError) error = NULL;
  const char *argv[] = {"gahshomar", "open", what, NULL};
  if (!g_spawn_async(NULL, (char **) argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, &error))
    g_warning("Gahshomar: %s", error->message);
  g_signal_emit(self, popup_signals[DONE], 0);
}

static void open_clicked(GtkButton *button, GahshomarPopup *self) {
  gahshomar_popup_open_app(self, self->selected);
}

static void new_clicked(GtkButton *button, GahshomarPopup *self) {
  gahshomar_popup_open_app(self, "--new");
}

void gahshomar_popup_reset(GahshomarPopup *self) {
  self->calendar = "persian";
  self->updating = TRUE;
  gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(self->cal_persian), TRUE);
  self->updating = FALSE;
  if (self->labels)
    today_clicked(NULL, self);
  else
    reload(self);
}

const char *gahshomar_popup_word(GahshomarPopup *self, const char *key) {
  return self->labels ? word(self, key) : "";
}

gboolean gahshomar_popup_is_persian(GahshomarPopup *self) {
  return self->persian;
}

/* ---- building ---- */

static GtkWidget *picker(GtkWidget **label, GtkWidget **popover) {
  GtkWidget *b = gtk_menu_button_new();
  GtkWidget *box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
  *label = gtk_label_new(NULL);
  gtk_label_set_xalign(GTK_LABEL(*label), 0);
  gtk_box_pack_start(GTK_BOX(box), *label, TRUE, TRUE, 0);
  gtk_box_pack_end(GTK_BOX(box), gtk_image_new_from_icon_name("pan-down-symbolic", GTK_ICON_SIZE_BUTTON), FALSE, FALSE, 0);
  gtk_container_add(GTK_CONTAINER(b), box);
  *popover = gtk_popover_new(b);
  gtk_menu_button_set_popover(GTK_MENU_BUTTON(b), *popover);
  return b;
}

static GtkWidget *picker_grid(void) {
  GtkWidget *g = gtk_grid_new();
  gtk_grid_set_column_homogeneous(GTK_GRID(g), TRUE);
  gtk_grid_set_row_homogeneous(GTK_GRID(g), TRUE);
  return g;
}

static GtkWidget *action(GahshomarPopup *self, GtkWidget **label, GCallback clicked) {
  GtkWidget *b = gtk_button_new();
  *label = gtk_label_new(NULL);
  gtk_label_set_xalign(GTK_LABEL(*label), 0);
  gtk_container_add(GTK_CONTAINER(b), *label);
  gtk_button_set_relief(GTK_BUTTON(b), GTK_RELIEF_NONE);
  g_signal_connect(b, "clicked", clicked, self);
  return b;
}

static GtkWidget *arrow(GahshomarPopup *self, const char *icon, GCallback clicked) {
  GtkWidget *b = gtk_button_new_from_icon_name(icon, GTK_ICON_SIZE_BUTTON);
  g_signal_connect(b, "clicked", clicked, self);
  return b;
}

static void gahshomar_popup_init(GahshomarPopup *self) {
  static gboolean styled = FALSE;
  if (!styled) {
    g_autoptr(GtkCssProvider) css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css, CSS, -1, NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(css),
                                              GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    styled = TRUE;
  }
  self->calendar = "persian";
  GtkBox *box = GTK_BOX(self);
  gtk_orientable_set_orientation(GTK_ORIENTABLE(self), GTK_ORIENTATION_VERTICAL);
  gtk_box_set_spacing(box, 6);
  gtk_container_set_border_width(GTK_CONTAINER(self), 12);
  gtk_widget_set_size_request(GTK_WIDGET(self), 300, -1);

  self->title = add_class(gtk_label_new(NULL), "gahshomar-title");
  self->other = add_class(add_class(gtk_label_new(NULL), "dim-label"), "gahshomar-small");
  gtk_label_set_xalign(GTK_LABEL(self->title), 0);
  gtk_label_set_xalign(GTK_LABEL(self->other), 0);
  /* The two dates close together. */
  GtkWidget *dates = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_box_pack_start(GTK_BOX(dates), self->title, FALSE, FALSE, 0);
  gtk_box_pack_start(GTK_BOX(dates), self->other, FALSE, FALSE, 0);
  gtk_box_pack_start(box, dates, FALSE, FALSE, 0);

  /* Persian | Gregorian, Today. */
  GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
  GtkWidget *two = add_class(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0), "linked");
  self->cal_persian = gtk_radio_button_new_with_label(NULL, "");
  self->cal_gregorian = gtk_radio_button_new_with_label_from_widget(GTK_RADIO_BUTTON(self->cal_persian), "");
  gtk_box_set_homogeneous(GTK_BOX(two), TRUE);
  GtkWidget *calendars[] = {self->cal_persian, self->cal_gregorian};
  for (int i = 0; i < 2; i++) {
    gtk_toggle_button_set_mode(GTK_TOGGLE_BUTTON(calendars[i]), FALSE);
    g_signal_connect(calendars[i], "toggled", G_CALLBACK(calendar_toggled), self);
    gtk_box_pack_start(GTK_BOX(two), calendars[i], TRUE, TRUE, 0);
  }
  self->today_button = gtk_button_new_with_label("");
  g_signal_connect(self->today_button, "clicked", G_CALLBACK(today_clicked), self);
  gtk_box_pack_start(GTK_BOX(row), two, TRUE, TRUE, 0);
  gtk_box_pack_end(GTK_BOX(row), self->today_button, FALSE, FALSE, 0);
  gtk_box_pack_start(box, row, FALSE, FALSE, 0);

  /* Arrows, month and year. */
  row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
  self->prev = arrow(self, "go-previous-symbolic", G_CALLBACK(step));
  self->next = arrow(self, "go-next-symbolic", G_CALLBACK(step));
  self->month_button = picker(&self->month_label, &self->month_popover);
  self->year_button = picker(&self->year_label, &self->year_popover);
  g_signal_connect(self->year_button, "toggled", G_CALLBACK(year_open), self);
  gtk_box_pack_start(GTK_BOX(row), self->prev, FALSE, FALSE, 0);
  gtk_box_pack_start(GTK_BOX(row), self->month_button, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(row), self->year_button, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(row), self->next, FALSE, FALSE, 0);
  gtk_box_pack_start(box, row, FALSE, FALSE, 0);

  self->month_grid = picker_grid();
  gtk_container_set_border_width(GTK_CONTAINER(self->month_popover), 6);
  gtk_container_add(GTK_CONTAINER(self->month_popover), self->month_grid);
  g_signal_connect_after(self->month_popover, "show", G_CALLBACK(picker_shown), self->month_grid);
  GtkWidget *years = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
  self->year_grid = picker_grid();
  self->year_prev = arrow(self, "go-previous-symbolic", G_CALLBACK(year_page));
  self->year_next = arrow(self, "go-next-symbolic", G_CALLBACK(year_page));
  gtk_widget_set_valign(self->year_prev, GTK_ALIGN_CENTER);
  gtk_widget_set_valign(self->year_next, GTK_ALIGN_CENTER);
  gtk_box_pack_start(GTK_BOX(years), self->year_prev, FALSE, FALSE, 0);
  gtk_box_pack_start(GTK_BOX(years), self->year_grid, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(years), self->year_next, FALSE, FALSE, 0);
  gtk_container_set_border_width(GTK_CONTAINER(self->year_popover), 6);
  gtk_container_add(GTK_CONTAINER(self->year_popover), years);
  gtk_widget_show_all(years);

  self->grid = gtk_grid_new();
  gtk_grid_set_column_homogeneous(GTK_GRID(self->grid), TRUE);
  gtk_box_pack_start(box, self->grid, FALSE, FALSE, 0);

  gtk_box_pack_start(box, gtk_separator_new(GTK_ORIENTATION_HORIZONTAL), FALSE, FALSE, 0);
  self->coming_title = add_class(add_class(gtk_label_new(NULL), "gahshomar-heading"), "gahshomar-small");
  gtk_label_set_xalign(GTK_LABEL(self->coming_title), 0);
  gtk_box_pack_start(box, self->coming_title, FALSE, FALSE, 0);
  self->coming = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
  gtk_box_pack_start(box, self->coming, FALSE, FALSE, 0);

  gtk_box_pack_start(box, gtk_separator_new(GTK_ORIENTATION_HORIZONTAL), FALSE, FALSE, 0);
  GtkWidget *actions = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_container_add(GTK_CONTAINER(actions), action(self, &self->open_label, G_CALLBACK(open_clicked)));
  gtk_container_add(GTK_CONTAINER(actions), action(self, &self->new_label, G_CALLBACK(new_clicked)));
  gtk_box_pack_start(box, actions, FALSE, FALSE, 0);
  gtk_container_foreach(GTK_CONTAINER(self), (GtkCallback) gtk_widget_show_all, NULL);

  self->cancel = g_cancellable_new();
  g_autoptr(GError) error = NULL;
  self->bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &error);
  if (!self->bus) {
    g_warning("Gahshomar: %s", error->message);
    return;
  }
  self->signals = g_dbus_connection_signal_subscribe(self->bus, BUS_NAME, INTERFACE, NULL, OBJECT_PATH, NULL,
                                                     G_DBUS_SIGNAL_FLAGS_NONE, on_signal, self, NULL);
  self->watch = g_bus_watch_name_on_connection(self->bus, BUS_NAME, G_BUS_NAME_WATCHER_FLAGS_AUTO_START,
                                               name_appeared, name_vanished, self, NULL);
  if (applets++ == 0)
    applet_name = g_bus_own_name_on_connection(self->bus, APPLET_NAME, G_BUS_NAME_OWNER_FLAGS_NONE, NULL, NULL, NULL, NULL);
}

static void gahshomar_popup_dispose(GObject *object) {
  GahshomarPopup *self = GAHSHOMAR_POPUP(object);
  GCancellable **calls[] = {&self->cancel, &self->month_call, &self->day_call};
  for (int i = 0; i < 3; i++) {
    if (*calls[i])
      g_cancellable_cancel(*calls[i]);
    g_clear_object(calls[i]);
  }
  if (self->bus && --applets == 0)
    g_bus_unown_name(applet_name);
  if (self->watch)
    g_bus_unwatch_name(self->watch);
  if (self->signals)
    g_dbus_connection_signal_unsubscribe(self->bus, self->signals);
  if (self->retry)
    g_source_remove(self->retry);
  self->watch = self->signals = self->retry = 0;
  g_clear_object(&self->bus);
  g_clear_pointer(&self->labels, json_object_unref);
  g_clear_pointer(&self->dates, json_object_unref);
  g_clear_pointer(&self->today, g_free);
  g_clear_pointer(&self->selected, g_free);
  G_OBJECT_CLASS(gahshomar_popup_parent_class)->dispose(object);
}

static void gahshomar_popup_class_init(GahshomarPopupClass *klass) {
  G_OBJECT_CLASS(klass)->dispose = gahshomar_popup_dispose;
  popup_signals[TODAY] = g_signal_new("today", G_TYPE_FROM_CLASS(klass), G_SIGNAL_RUN_LAST, 0, NULL, NULL, NULL,
                                      G_TYPE_NONE, 2, G_TYPE_STRING, G_TYPE_STRING);
  popup_signals[DONE] = g_signal_new("done", G_TYPE_FROM_CLASS(klass), G_SIGNAL_RUN_LAST, 0, NULL, NULL, NULL,
                                     G_TYPE_NONE, 0);
}

GtkWidget *gahshomar_popup_new(void) {
  return g_object_new(GAHSHOMAR_TYPE_POPUP, NULL);
}
