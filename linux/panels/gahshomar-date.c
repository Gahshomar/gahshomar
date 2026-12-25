#include "gahshomar-date.h"

/* The popup says it already, and the tooltip would lie over it. */
static void tooltip_when_closed(GahshomarDate *self) {
  gtk_widget_set_has_tooltip(self->button, !gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(self->button)));
}

static void today(GahshomarPopup *popup, const char *text, const char *long_date, GahshomarDate *self) {
  gtk_label_set_text(GTK_LABEL(self->label), text);
  gahshomar_label_set_language(GTK_LABEL(self->label), gahshomar_popup_is_persian(popup));
  g_autofree char *tip = g_markup_printf_escaped("<span lang='%s'>%s</span>",
                                                 gahshomar_popup_is_persian(popup) ? "fa" : "en", long_date);
  gtk_widget_set_tooltip_markup(self->button, tip);
  tooltip_when_closed(self);
}

static void done(GahshomarPopup *popup, GahshomarDate *self) {
  gtk_widget_hide(self->window);
}

/* However the month closes, the button comes up again. */
static void closed(GtkWidget *window, GahshomarDate *self) {
  gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(self->button), FALSE);
}

static void toggled(GtkToggleButton *button, GahshomarDate *self) {
  tooltip_when_closed(self);
  if (gtk_toggle_button_get_active(button))
    gahshomar_popup_reset(GAHSHOMAR_POPUP(self->popup));
  else
    gtk_widget_hide(self->window);
}

void gahshomar_date_set_vertical(GahshomarDate *self, gboolean vertical) {
  gtk_label_set_angle(GTK_LABEL(self->label), vertical ? 270 : 0);
}

GtkWidget *gahshomar_date_window_new(void) {
  GtkWindow *window = GTK_WINDOW(gtk_window_new(GTK_WINDOW_TOPLEVEL));
  gtk_window_set_type_hint(window, GDK_WINDOW_TYPE_HINT_UTILITY);
  gtk_window_set_decorated(window, FALSE);
  gtk_window_set_resizable(window, FALSE);
  gtk_window_set_skip_taskbar_hint(window, TRUE);
  gtk_window_set_skip_pager_hint(window, TRUE);
  gtk_window_set_keep_above(window, TRUE);
  gtk_window_stick(window);
  gtk_window_set_title(window, "Gahshomar Persian Calendar");
  return GTK_WIDGET(window);
}

void gahshomar_date_init(GahshomarDate *self, GtkWidget *button, GtkWidget *window) {
  self->button = button;
  self->label = gtk_label_new(NULL);
  gtk_container_add(GTK_CONTAINER(button), self->label);
  gtk_widget_show_all(button);

  self->window = window;
  self->popup = gahshomar_popup_new();
  GtkWidget *inside = self->popup;
  if (GTK_IS_WINDOW(window)) {
    inside = gtk_frame_new(NULL);
    gtk_container_add(GTK_CONTAINER(inside), self->popup);
  }
  gtk_container_add(GTK_CONTAINER(window), inside);
  gtk_widget_show_all(inside);

  g_signal_connect(self->popup, "today", G_CALLBACK(today), self);
  g_signal_connect(self->popup, "done", G_CALLBACK(done), self);
  g_signal_connect(self->window, "hide", G_CALLBACK(closed), self);
  if (GTK_IS_WINDOW(window))
    g_signal_connect(window, "delete-event", G_CALLBACK(gtk_widget_hide_on_delete), NULL);
  g_signal_connect(self->button, "toggled", G_CALLBACK(toggled), self);
}

void gahshomar_date_clear(GahshomarDate *self) {
  g_signal_handlers_disconnect_by_data(self->window, self);
  gtk_widget_destroy(self->window);
}
