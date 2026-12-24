#include "my_application.h"

#include <cctype>
#include <cstring>
#include <string>

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  char* custom_title;
  char* custom_icon_path;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static std::string sanitize_standalone_app_id(const char* raw_id) {
  if (raw_id == nullptr || raw_id[0] == '\0') {
    return APPLICATION_ID;
  }
  std::string out;
  for (const char* p = raw_id; *p != '\0'; ++p) {
    unsigned char ch = static_cast<unsigned char>(*p);
    if (std::isalnum(ch)) {
      out.push_back(static_cast<char>(std::tolower(ch)));
    } else {
      out.push_back('_');
    }
  }
  while (!out.empty() && out.front() == '_') out.erase(out.begin());
  while (!out.empty() && out.back() == '_') out.pop_back();
  if (out.empty()) out = "app";
  if (out.size() > 60) {
    out.resize(60);
    while (!out.empty() && out.back() == '_') out.pop_back();
  }
  if (out.empty() || !std::isalpha(static_cast<unsigned char>(out.front()))) {
    out = "q_" + out;
  }
  return "dev.quds.qapp." + out;
}

static const char* find_cli_flag(int argc, char** argv, const char* flag) {
  const size_t flag_len = std::strlen(flag);
  for (int i = 1; i < argc; ++i) {
    if (argv[i] == nullptr) continue;
    if (std::strcmp(argv[i], flag) == 0 && i + 1 < argc) {
      return argv[i + 1];
    }
    if (std::strncmp(argv[i], flag, flag_len) == 0 &&
        argv[i][flag_len] == '=') {
      return argv[i] + flag_len + 1;
    }
  }
  return nullptr;
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  const char* window_title =
      (self->custom_title != nullptr && self->custom_title[0] != '\0')
          ? self->custom_title
          : "Quds Player";
  gtk_window_set_title(window, window_title);

  if (self->custom_icon_path != nullptr && self->custom_icon_path[0] != '\0') {
    GError* icon_err = nullptr;
    gtk_window_set_icon_from_file(window, self->custom_icon_path, &icon_err);
    if (icon_err != nullptr) {
      g_error_free(icon_err);
    }
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->custom_title, g_free);
  g_clear_pointer(&self->custom_icon_path, g_free);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->custom_title = nullptr;
  self->custom_icon_path = nullptr;
}

MyApplication* my_application_new(int argc, char** argv) {
  const char* app_id_arg = find_cli_flag(argc, argv, "--app-id");
  const char* title_arg = find_cli_flag(argc, argv, "--title");
  const char* icon_arg = find_cli_flag(argc, argv, "--icon");

  std::string resolved_id = (app_id_arg != nullptr && app_id_arg[0] != '\0')
                                ? sanitize_standalone_app_id(app_id_arg)
                                : std::string(APPLICATION_ID);

  // Set GTK program name & application-id so GNOME/KDE/Wayland match this
  // running window to the standalone .desktop file's StartupWMClass & icon.
  g_set_prgname(resolved_id.c_str());

  MyApplication* app = MY_APPLICATION(g_object_new(
      my_application_get_type(), "application-id", resolved_id.c_str(), "flags",
      G_APPLICATION_NON_UNIQUE, nullptr));

  if (title_arg != nullptr && title_arg[0] != '\0') {
    app->custom_title = g_strdup(title_arg);
  }
  if (icon_arg != nullptr && icon_arg[0] != '\0') {
    app->custom_icon_path = g_strdup(icon_arg);
  }
  return app;
}
