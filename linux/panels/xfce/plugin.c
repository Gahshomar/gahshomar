/* The Xfce panel plugin: today's Persian date, and the month in a popup. */
#include <gtk/gtk.h>
#include <libxfce4panel/libxfce4panel.h>

#include "gahshomar-popup.h"

typedef struct {
  XfcePanelPlugin *plugin;
  GtkWidget *button, *label, *window, *popup;
} Applet;

/* The popup says it already, and the tooltip would lie over it. */
static void tooltip_when_closed(Applet *a) {
  gtk_widget_set_has_tooltip(a->button, !gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(a->button)));
}

static void today(GahshomarPopup *popup, const char *text, const char *long_date, Applet *a) {
  gtk_label_set_text(GTK_LABEL(a->label), text);
  gahshomar_label_set_language(GTK_LABEL(a->label), gahshomar_popup_is_persian(popup));
  g_autofree char *tip = g_markup_printf_escaped("<span lang='%s'>%s</span>",
                                                 gahshomar_popup_is_persian(popup) ? "fa" : "en", long_date);
  gtk_widget_set_tooltip_markup(a->button, tip);
  tooltip_when_closed(a);
}

static void close_popup(GahshomarPopup *popup, Applet *a) {
  gtk_widget_hide(a->window);
}

/* However the popup closes, the button comes up again. */
static void closed(GtkWidget *window, Applet *a) {
  gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(a->button), FALSE);
}

static void toggled(GtkToggleButton *button, Applet *a) {
  tooltip_when_closed(a);
  if (!gtk_toggle_button_get_active(button)) {
    gtk_widget_hide(a->window);
    return;
  }
  gahshomar_popup_reset(GAHSHOMAR_POPUP(a->popup));
  xfce_panel_plugin_popup_window(a->plugin, GTK_WINDOW(a->window), a->button);
}

/* On a vertical panel the date runs along it; on a deskbar it lies flat. */
static void mode_changed(XfcePanelPlugin *plugin, XfcePanelPluginMode mode, Applet *a) {
  gtk_label_set_angle(GTK_LABEL(a->label), mode == XFCE_PANEL_PLUGIN_MODE_VERTICAL ? 270 : 0);
}

/* The plugin is as large as the date asks. */
static gboolean size_changed(XfcePanelPlugin *plugin, int size, Applet *a) {
  return TRUE;
}

/* Properties in the plugin's menu: the app's settings (language, month names, panel text). */
static void configure(XfcePanelPlugin *plugin, Applet *a) {
  gahshomar_popup_open_app(GAHSHOMAR_POPUP(a->popup), "--settings");
}

static void free_data(XfcePanelPlugin *plugin, Applet *a) {
  g_signal_handlers_disconnect_by_data(a->window, a);
  gtk_widget_destroy(a->window);
  g_free(a);
}

static void construct(XfcePanelPlugin *plugin) {
  Applet *a = g_new0(Applet, 1);
  a->plugin = plugin;
  a->button = xfce_panel_create_toggle_button();
  a->label = gtk_label_new(NULL);
  gtk_container_add(GTK_CONTAINER(a->button), a->label);
  gtk_container_add(GTK_CONTAINER(plugin), a->button);
  gtk_widget_show_all(a->button);
  xfce_panel_plugin_add_action_widget(plugin, a->button);

  a->window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_type_hint(GTK_WINDOW(a->window), GDK_WINDOW_TYPE_HINT_UTILITY);
  gtk_window_set_decorated(GTK_WINDOW(a->window), FALSE);
  gtk_window_set_resizable(GTK_WINDOW(a->window), FALSE);
  gtk_window_set_skip_taskbar_hint(GTK_WINDOW(a->window), TRUE);
  gtk_window_set_skip_pager_hint(GTK_WINDOW(a->window), TRUE);
  gtk_window_set_keep_above(GTK_WINDOW(a->window), TRUE);
  gtk_window_stick(GTK_WINDOW(a->window));
  gtk_window_set_title(GTK_WINDOW(a->window), "Gahshomar Persian Calendar");
  a->popup = gahshomar_popup_new();
  GtkWidget *frame = gtk_frame_new(NULL);
  gtk_container_add(GTK_CONTAINER(frame), a->popup);
  gtk_container_add(GTK_CONTAINER(a->window), frame);
  gtk_widget_show_all(frame);

  g_signal_connect(a->popup, "today", G_CALLBACK(today), a);
  g_signal_connect(a->popup, "done", G_CALLBACK(close_popup), a);
  g_signal_connect(a->window, "hide", G_CALLBACK(closed), a);
  g_signal_connect(a->window, "delete-event", G_CALLBACK(gtk_widget_hide_on_delete), NULL);
  g_signal_connect(a->button, "toggled", G_CALLBACK(toggled), a);
  g_signal_connect(plugin, "mode-changed", G_CALLBACK(mode_changed), a);
  g_signal_connect(plugin, "size-changed", G_CALLBACK(size_changed), a);
  g_signal_connect(plugin, "configure-plugin", G_CALLBACK(configure), a);
  g_signal_connect(plugin, "free-data", G_CALLBACK(free_data), a);
  xfce_panel_plugin_menu_show_configure(plugin);
  mode_changed(plugin, xfce_panel_plugin_get_mode(plugin), a);
}

XFCE_PANEL_PLUGIN_REGISTER(construct)
