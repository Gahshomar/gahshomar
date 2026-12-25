/* The month popup of the GTK 3 panels (Xfce, MATE, Budgie), and today's date for
 * the panel itself. Everything shown comes from Gahshomar's D-Bus service
 * (linux/dbus), which D-Bus starts when it is not running. */
#pragma once

#include <gtk/gtk.h>

G_BEGIN_DECLS

#define GAHSHOMAR_TYPE_POPUP (gahshomar_popup_get_type())
G_DECLARE_FINAL_TYPE(GahshomarPopup, gahshomar_popup, GAHSHOMAR, POPUP, GtkBox)

/* Signals:
 *   "today" (const char *text, const char *long_date): the panel's text (the Persian
 *           date, as set in the app) and the full date for its tooltip; at the start,
 *           at midnight and when the app's settings change.
 *   "done": something was opened; close the popup. */
GtkWidget *gahshomar_popup_new(void);

/* Call when the popup opens: back to today's Persian month. */
void gahshomar_popup_reset(GahshomarPopup *self);

/* `gahshomar open WHAT`: a day (YYYY-MM-DD), "--new" or "--settings". */
void gahshomar_popup_open_app(GahshomarPopup *self, const char *what);

/* Persian letters and digits in `label`, whatever the desktop's language. */
void gahshomar_label_set_language(GtkLabel *label, gboolean persian);

/* One of the service's words (Labels), "" before it has answered. */
const char *gahshomar_popup_word(GahshomarPopup *self, const char *key);

/* Whether the app's language is Persian. */
gboolean gahshomar_popup_is_persian(GahshomarPopup *self);

G_END_DECLS
