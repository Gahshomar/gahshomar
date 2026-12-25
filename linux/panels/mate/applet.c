/* The MATE panel applet: today's Persian date, and the month in a popup. */
#include <gtk/gtk.h>
#include <mate-panel-applet.h>

#include "gahshomar-date.h"

typedef struct {
  MatePanelApplet *applet;
  GahshomarDate date;
} Applet;

/* Beside the panel, along the button, and inside the screen. */
static void place(Applet *a) {
  GtkWidget *window = a->date.window, *panel = gtk_widget_get_toplevel(a->date.button);
  gtk_window_set_transient_for(GTK_WINDOW(window), GTK_WINDOW(panel));
  gtk_widget_realize(window);
  GdkRectangle r = {0, 0, gtk_widget_get_allocated_width(a->date.button), gtk_widget_get_allocated_height(a->date.button)};
  gtk_widget_translate_coordinates(a->date.button, panel, 0, 0, &r.x, &r.y);
  GdkGravity from, to;
  switch (mate_panel_applet_get_orient(a->applet)) {
  case MATE_PANEL_APPLET_ORIENT_UP: from = GDK_GRAVITY_NORTH_WEST; to = GDK_GRAVITY_SOUTH_WEST; break;
  case MATE_PANEL_APPLET_ORIENT_LEFT: from = GDK_GRAVITY_NORTH_WEST; to = GDK_GRAVITY_NORTH_EAST; break;
  case MATE_PANEL_APPLET_ORIENT_RIGHT: from = GDK_GRAVITY_NORTH_EAST; to = GDK_GRAVITY_NORTH_WEST; break;
  default: from = GDK_GRAVITY_SOUTH_WEST; to = GDK_GRAVITY_NORTH_WEST; break;
  }
  gdk_window_move_to_rect(gtk_widget_get_window(window), &r, from, to, GDK_ANCHOR_SLIDE, 0, 0);
}

static void toggled(GtkToggleButton *button, Applet *a) {
  if (!gtk_toggle_button_get_active(button))
    return;
  place(a);
  /* Marco gives a window like this the keyboard only when asked, once it is there. */
  gtk_widget_show(a->date.window);
  gtk_window_present_with_time(GTK_WINDOW(a->date.window), gtk_get_current_event_time());
}

/* The month grows and shrinks with its weeks and events: it stays at the panel. */
static void resized(GtkWidget *window, GdkRectangle *size, Applet *a) {
  if (gtk_widget_get_visible(window))
    place(a);
}

static gboolean key_pressed(GtkWidget *window, GdkEventKey *event, Applet *a) {
  if (event->keyval != GDK_KEY_Escape)
    return FALSE;
  gtk_widget_hide(window);
  return TRUE;
}

/* A click elsewhere closes the month. On its button, the button does. */
static gboolean unfocused(GtkWidget *window, GdkEventFocus *event, Applet *a) {
  GtkWidget *panel = gtk_widget_get_toplevel(a->date.button), *button = a->date.button;
  GdkDevice *pointer = gdk_seat_get_pointer(gdk_display_get_default_seat(gtk_widget_get_display(panel)));
  int x, y;
  gdk_window_get_device_position(gtk_widget_get_window(panel), pointer, &x, &y, NULL);
  gtk_widget_translate_coordinates(panel, button, x, y, &x, &y);
  if (x < 0 || y < 0 || x >= gtk_widget_get_allocated_width(button) || y >= gtk_widget_get_allocated_height(button))
    gtk_widget_hide(window);
  return FALSE;
}

static void turned(MatePanelApplet *applet, MatePanelAppletOrient orient, Applet *a) {
  gahshomar_date_set_vertical(&a->date, orient == MATE_PANEL_APPLET_ORIENT_LEFT || orient == MATE_PANEL_APPLET_ORIENT_RIGHT);
}

static void destroyed(GtkWidget *applet, Applet *a) {
  gahshomar_date_clear(&a->date);
  g_free(a);
}

/* MATE's menus are made of GTK's old actions. */
G_GNUC_BEGIN_IGNORE_DEPRECATIONS
static void settings(GtkAction *action, Applet *a) {
  gahshomar_popup_open_app(GAHSHOMAR_POPUP(a->date.popup), "--settings");
}

/* Preferences in the applet's menu, in GTK's own words: the app's settings. */
static void add_menu(Applet *a) {
  GtkActionGroup *actions = gtk_action_group_new("Gahshomar");
  const GtkActionEntry entry = {"Settings", "gtk-preferences", NULL, NULL, NULL, G_CALLBACK(settings)};
  gtk_action_group_add_actions(actions, &entry, 1, a);
  mate_panel_applet_setup_menu(a->applet, "<menuitem name='Settings' action='Settings'/>", actions);
  g_object_unref(actions);
}
G_GNUC_END_IGNORE_DEPRECATIONS

static gboolean fill(MatePanelApplet *applet, const char *id, gpointer data) {
  if (!g_str_equal(id, "GahshomarApplet"))
    return FALSE;
  Applet *a = g_new0(Applet, 1);
  a->applet = applet;
  GtkWidget *button = gtk_toggle_button_new();
  gtk_button_set_relief(GTK_BUTTON(button), GTK_RELIEF_NONE);
  gtk_widget_set_name(button, "gahshomar-applet-button");
  gahshomar_date_init(&a->date, button, gahshomar_date_window_new());
  gtk_container_add(GTK_CONTAINER(applet), button);
  mate_panel_applet_set_flags(applet, MATE_PANEL_APPLET_EXPAND_MINOR);
  mate_panel_applet_set_background_widget(applet, GTK_WIDGET(applet));

  g_signal_connect(button, "toggled", G_CALLBACK(toggled), a);
  g_signal_connect(a->date.window, "size-allocate", G_CALLBACK(resized), a);
  g_signal_connect(a->date.window, "key-press-event", G_CALLBACK(key_pressed), a);
  g_signal_connect(a->date.window, "focus-out-event", G_CALLBACK(unfocused), a);
  g_signal_connect(applet, "change-orient", G_CALLBACK(turned), a);
  g_signal_connect(applet, "destroy", G_CALLBACK(destroyed), a);
  turned(applet, mate_panel_applet_get_orient(applet), a);
  add_menu(a);
  gtk_widget_show(GTK_WIDGET(applet));
  return TRUE;
}

MATE_PANEL_APPLET_IN_PROCESS_FACTORY("GahshomarAppletFactory", PANEL_TYPE_APPLET, "Gahshomar", fill, NULL)
