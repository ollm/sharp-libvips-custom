#ifndef SHARP_CUSTOM_GLIB_WRAPPER_H
#define SHARP_CUSTOM_GLIB_WRAPPER_H

#include <glib-object.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(__has_attribute)
#if __has_attribute(retain)
#define VIPS_G_WRAPPER_RETAIN __attribute__((retain))
#else
#define VIPS_G_WRAPPER_RETAIN
#endif
#elif defined(__GNUC__) && __GNUC__ >= 11
#define VIPS_G_WRAPPER_RETAIN __attribute__((retain))
#else
#define VIPS_G_WRAPPER_RETAIN
#endif

#define VIPS_G_WRAPPER_EXPORT \
  __attribute__((visibility("default"), used)) VIPS_G_WRAPPER_RETAIN

VIPS_G_WRAPPER_EXPORT gpointer vips_g_object_ref(gpointer object);
VIPS_G_WRAPPER_EXPORT void vips_g_object_unref(gpointer object);
VIPS_G_WRAPPER_EXPORT void vips_g_value_unset(GValue *value);
VIPS_G_WRAPPER_EXPORT gpointer vips_g_malloc(gsize n_bytes);
VIPS_G_WRAPPER_EXPORT void vips_g_free(gpointer mem);
VIPS_G_WRAPPER_EXPORT gulong vips_g_signal_connect_data(
  gpointer instance,
  const gchar *detailed_signal,
  GCallback c_handler,
  gpointer data,
  GClosureNotify notify,
  GConnectFlags connect_flags
);
VIPS_G_WRAPPER_EXPORT guint vips_g_log_set_handler(
  const gchar *log_domain,
  GLogLevelFlags log_levels,
  GLogFunc log_func,
  gpointer user_data
);
VIPS_G_WRAPPER_EXPORT gboolean vips_g_utf8_validate(
  const gchar *str,
  gssize max_len,
  const gchar **end
);

#ifdef __cplusplus
}
#endif

#endif
