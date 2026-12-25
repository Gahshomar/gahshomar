/* Today's Persian date as a button, and the month it opens: the part that the Xfce, MATE
 * and Budgie panels share. */
#pragma once

#include "gahshomar-popup.h"

typedef struct {
  GtkWidget *button; /* a toggle button, pressed while the month is open; for the panel */
  GtkWidget *label, *popup;
  GtkWidget *window; /* what the month is in: a window, or a panel's own popover */
} GahshomarDate;

/* `button` is the panel's own kind of toggle button, `window` an empty container that
 * can be shown and hidden. The panel shows it, in its own handler of "toggled". */
void gahshomar_date_init(GahshomarDate *self, GtkWidget *button, GtkWidget *window);

/* A window without a title bar, for the panels that have no popover of their own. */
GtkWidget *gahshomar_date_window_new(void);

/* Takes the month away, and with it every signal; the panel destroys the button. */
void gahshomar_date_clear(GahshomarDate *self);

/* On a vertical panel the date runs along it. */
void gahshomar_date_set_vertical(GahshomarDate *self, gboolean vertical);
