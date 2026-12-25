/* Today's Persian date as a button, with the month in a window of its own: the part
 * that the Xfce and MATE panels share. */
#pragma once

#include "gahshomar-popup.h"

typedef struct {
  GtkWidget *button; /* a toggle button, pressed while the month is open; for the panel */
  GtkWidget *label, *window, *popup;
} GahshomarDate;

/* `button` is the panel's own kind of toggle button. */
void gahshomar_date_init(GahshomarDate *self, GtkWidget *button);

/* Takes the month away, and with it every signal; the panel destroys the button. */
void gahshomar_date_clear(GahshomarDate *self);

/* On a vertical panel the date runs along it. */
void gahshomar_date_set_vertical(GahshomarDate *self, gboolean vertical);
