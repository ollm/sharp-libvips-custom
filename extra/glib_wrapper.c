#include "glib_wrapper.h"

gpointer vips_g_object_ref(gpointer object) {
  return g_object_ref(object);
}

void vips_g_object_unref(gpointer object) {
  g_object_unref(object);
}

void vips_g_value_unset(GValue *value) {
  g_value_unset(value);
}

gpointer vips_g_malloc(gsize n_bytes) {
  return g_malloc(n_bytes);
}

void vips_g_free(gpointer mem) {
  g_free(mem);
}

gulong vips_g_signal_connect_data(
  gpointer instance,
  const gchar *detailed_signal,
  GCallback c_handler,
  gpointer data,
  GClosureNotify notify,
  GConnectFlags connect_flags
) {
  return g_signal_connect_data(
    instance, detailed_signal, c_handler, data, notify, connect_flags
  );
}

guint vips_g_log_set_handler(
  const gchar *log_domain,
  GLogLevelFlags log_levels,
  GLogFunc log_func,
  gpointer user_data
) {
  return g_log_set_handler(log_domain, log_levels, log_func, user_data);
}

gboolean vips_g_utf8_validate(
  const gchar *str,
  gssize max_len,
  const gchar **end
) {
  return g_utf8_validate(str, max_len, end);
}

typedef void (*VipsGWrapperReference)(void);

__attribute__((visibility("default"), used))
VipsGWrapperReference const vips_wrapper_references[] = {
  (VipsGWrapperReference)vips_g_object_ref,
  (VipsGWrapperReference)vips_g_object_unref,
  (VipsGWrapperReference)vips_g_value_unset,
  (VipsGWrapperReference)vips_g_malloc,
  (VipsGWrapperReference)vips_g_free,
  (VipsGWrapperReference)vips_g_signal_connect_data,
  (VipsGWrapperReference)vips_g_log_set_handler,
  (VipsGWrapperReference)vips_g_utf8_validate
};
