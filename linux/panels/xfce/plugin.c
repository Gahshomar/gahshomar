/* The Xfce panel plugin: today's Persian date, and the month in a popup. */
#include <gtk/gtk.h>
#include <libxfce4panel/libxfce4panel.h>

#include "gahshomar-date.h"

typedef struct {
  XfcePanelPlugin *plugin;
  GahshomarDate date;
} Applet;

static void toggled(GtkToggleButton *button, Applet *a) {
  if (gtk_toggle_button_get_active(button))
    xfce_panel_plugin_popup_window(a->plugin, GTK_WINDOW(a->date.window), a->date.button);
}

/* On a deskbar the date lies flat. */
static void mode_changed(XfcePanelPlugin *plugin, XfcePanelPluginMode mode, Applet *a) {
  gahshomar_date_set_vertical(&a->date, mode == XFCE_PANEL_PLUGIN_MODE_VERTICAL);
}

/* The plugin is as large as the date asks. */
static gboolean size_changed(XfcePanelPlugin *plugin, int size, Applet *a) {
  return TRUE;
}

/* Properties in the plugin's menu: the app's settings (language, month names, panel text). */
static void configure(XfcePanelPlugin *plugin, Applet *a) {
  gahshomar_popup_open_app(GAHSHOMAR_POPUP(a->date.popup), "--settings");
}

static void free_data(XfcePanelPlugin *plugin, Applet *a) {
  gahshomar_date_clear(&a->date);
  g_free(a);
}

static void construct(XfcePanelPlugin *plugin) {
  Applet *a = g_new0(Applet, 1);
  a->plugin = plugin;
  gahshomar_date_init(&a->date, xfce_panel_create_toggle_button(), gahshomar_date_window_new());
  gtk_container_add(GTK_CONTAINER(plugin), a->date.button);
  xfce_panel_plugin_add_action_widget(plugin, a->date.button);

  g_signal_connect(a->date.button, "toggled", G_CALLBACK(toggled), a);
  g_signal_connect(plugin, "mode-changed", G_CALLBACK(mode_changed), a);
  g_signal_connect(plugin, "size-changed", G_CALLBACK(size_changed), a);
  g_signal_connect(plugin, "configure-plugin", G_CALLBACK(configure), a);
  g_signal_connect(plugin, "free-data", G_CALLBACK(free_data), a);
  xfce_panel_plugin_menu_show_configure(plugin);
  mode_changed(plugin, xfce_panel_plugin_get_mode(plugin), a);
}

XFCE_PANEL_PLUGIN_REGISTER(construct)
