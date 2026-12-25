/* The Budgie panel applet: today's Persian date, and the month in Budgie's own popover. */
#include <gtk/gtk.h>
#include <libpeas.h>
#include <plugin.h>

#include "gahshomar-date.h"

#define GAHSHOMAR_TYPE_BUDGIE_APPLET (gahshomar_budgie_applet_get_type())
/* Budgie declares its type by hand, without this. */
G_DEFINE_AUTOPTR_CLEANUP_FUNC(BudgieApplet, g_object_unref)
G_DECLARE_FINAL_TYPE(GahshomarBudgieApplet, gahshomar_budgie_applet, GAHSHOMAR, BUDGIE_APPLET, BudgieApplet)

struct _GahshomarBudgieApplet {
  BudgieApplet parent;
  GahshomarDate date;
  BudgiePopoverManager *popovers; /* the panel's */
};

G_DEFINE_DYNAMIC_TYPE(GahshomarBudgieApplet, gahshomar_budgie_applet, BUDGIE_TYPE_APPLET)

static void toggled(GtkToggleButton *button, GahshomarBudgieApplet *self) {
  if (gtk_toggle_button_get_active(button) && self->popovers)
    budgie_popover_manager_show_popover(self->popovers, self->date.button);
}

/* With the month open, a press on its button closes it, before the release opens it again. */
static gboolean pressed(GtkWidget *button, GdkEventButton *event, GahshomarBudgieApplet *self) {
  if (event->button != GDK_BUTTON_PRIMARY || !gtk_widget_get_visible(self->date.window))
    return GDK_EVENT_PROPAGATE;
  gtk_widget_hide(self->date.window);
  return GDK_EVENT_STOP;
}

static void update_popovers(BudgieApplet *applet, BudgiePopoverManager *manager) {
  GahshomarBudgieApplet *self = GAHSHOMAR_BUDGIE_APPLET(applet);
  self->popovers = manager;
  budgie_popover_manager_register_popover(manager, self->date.button, GTK_POPOVER(self->date.window));
}

static void panel_position_changed(BudgieApplet *applet, BudgiePanelPosition position) {
  gahshomar_date_set_vertical(&GAHSHOMAR_BUDGIE_APPLET(applet)->date,
                              position == BUDGIE_PANEL_POSITION_LEFT || position == BUDGIE_PANEL_POSITION_RIGHT);
}

static gboolean supports_settings(BudgieApplet *applet) {
  return TRUE;
}

static void settings_clicked(GtkButton *button, GahshomarBudgieApplet *self) {
  gahshomar_popup_open_app(GAHSHOMAR_POPUP(self->date.popup), "--settings");
}

/* In Budgie's settings, beside the applet's name: a button to the app's own. */
static GtkWidget *get_settings_ui(BudgieApplet *applet) {
  GahshomarBudgieApplet *self = GAHSHOMAR_BUDGIE_APPLET(applet);
  GtkWidget *button = gtk_button_new_with_label(gahshomar_popup_word(GAHSHOMAR_POPUP(self->date.popup), "settings"));
  gtk_widget_set_halign(button, GTK_ALIGN_START);
  gtk_widget_set_valign(button, GTK_ALIGN_START);
  g_signal_connect_object(button, "clicked", G_CALLBACK(settings_clicked), self, 0);
  gtk_widget_show(button);
  return g_object_ref_sink(button); /* Budgie owns what it gets */
}

static void gahshomar_budgie_applet_dispose(GObject *object) {
  GahshomarBudgieApplet *self = GAHSHOMAR_BUDGIE_APPLET(object);
  if (self->date.window) {
    gahshomar_date_clear(&self->date);
    self->date.window = NULL;
  }
  G_OBJECT_CLASS(gahshomar_budgie_applet_parent_class)->dispose(object);
}

static void gahshomar_budgie_applet_class_init(GahshomarBudgieAppletClass *klass) {
  BudgieAppletClass *applet = BUDGIE_APPLET_CLASS(klass);
  applet->update_popovers = update_popovers;
  applet->panel_position_changed = panel_position_changed;
  applet->supports_settings = supports_settings;
  applet->get_settings_ui = get_settings_ui;
  G_OBJECT_CLASS(klass)->dispose = gahshomar_budgie_applet_dispose;
}

static void gahshomar_budgie_applet_class_finalize(GahshomarBudgieAppletClass *klass) {
}

static void gahshomar_budgie_applet_init(GahshomarBudgieApplet *self) {
  GtkWidget *button = gtk_toggle_button_new();
  gtk_style_context_add_class(gtk_widget_get_style_context(button), "flat");
  gahshomar_date_init(&self->date, button, budgie_popover_new(button));
  gtk_widget_set_direction(self->date.window, GTK_TEXT_DIR_LTR);
  g_signal_connect(button, "toggled", G_CALLBACK(toggled), self);
  g_signal_connect(button, "button-press-event", G_CALLBACK(pressed), self);
  gtk_container_add(GTK_CONTAINER(self), button);
  gtk_widget_show(GTK_WIDGET(self));
}

/* ---- the plugin ---- */

#define GAHSHOMAR_TYPE_BUDGIE_PLUGIN (gahshomar_budgie_plugin_get_type())
G_DECLARE_FINAL_TYPE(GahshomarBudgiePlugin, gahshomar_budgie_plugin, GAHSHOMAR, BUDGIE_PLUGIN, GObject)

struct _GahshomarBudgiePlugin {
  GObject parent;
};

static BudgieApplet *get_panel_widget(BudgiePlugin *plugin, char *uuid) {
  return g_object_ref_sink(g_object_new(GAHSHOMAR_TYPE_BUDGIE_APPLET, NULL));
}

static void plugin_iface_init(BudgiePluginIface *iface) {
  iface->get_panel_widget = get_panel_widget;
}

G_DEFINE_DYNAMIC_TYPE_EXTENDED(GahshomarBudgiePlugin, gahshomar_budgie_plugin, G_TYPE_OBJECT, 0,
                               G_IMPLEMENT_INTERFACE_DYNAMIC(BUDGIE_TYPE_PLUGIN, plugin_iface_init))

static void gahshomar_budgie_plugin_class_init(GahshomarBudgiePluginClass *klass) {
}

static void gahshomar_budgie_plugin_class_finalize(GahshomarBudgiePluginClass *klass) {
}

static void gahshomar_budgie_plugin_init(GahshomarBudgiePlugin *self) {
}

G_MODULE_EXPORT void peas_register_types(PeasObjectModule *module) {
  gahshomar_budgie_applet_register_type(G_TYPE_MODULE(module));
  gahshomar_budgie_plugin_register_type(G_TYPE_MODULE(module));
  peas_object_module_register_extension_type(module, BUDGIE_TYPE_PLUGIN, GAHSHOMAR_TYPE_BUDGIE_PLUGIN);
}
