#ifndef FLUTTER_MY_APPLICATION_H_
#define FLUTTER_MY_APPLICATION_H_

#include <gtk/gtk.h>

G_DECLARE_FINAL_TYPE(MyApplication,
                     my_application,
                     MY,
                     APPLICATION,
                     GtkApplication)

/**
 * my_application_new:
 *
 * Creates a new Flutter-based application, honoring optional standalone
 * CLI flags (`--app-id`, `--title`, `--icon`) so each standalone `.qapp`
 * appears with its own window title, icon, and StartupWMClass in Linux DEs.
 *
 * Returns: a new #MyApplication.
 */
MyApplication* my_application_new(int argc, char** argv);

#endif  // FLUTTER_MY_APPLICATION_H_
