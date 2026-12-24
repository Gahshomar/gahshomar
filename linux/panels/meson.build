# The panel applets written in C. Each is built when its panel's library is there:
#   meson setup build linux/panels --prefix=/usr && meson install -C build
project('gahshomar-panels', 'c', version: '6.0.0', license: 'MIT', meson_version: '>=0.60',
  default_options: ['c_std=gnu11', 'warning_level=2', 'buildtype=release'])
# GTK's own idiom casts callbacks that take fewer arguments.
add_project_arguments('-Wno-unused-parameter', '-Wno-cast-function-type', language: 'c')

popup = declare_dependency(sources: files('gahshomar-popup.c'), include_directories: '.',
  dependencies: [dependency('gtk+-3.0', version: '>=3.22'), dependency('json-glib-1.0', version: '>=1.6')])
prefix = get_option('prefix')

# xfce_panel_plugin_popup_window came with 4.18.
xfce = dependency('libxfce4panel-2.0', version: '>=4.18', required: get_option('xfce'))
if xfce.found()
  shared_module('gahshomar', 'xfce/plugin.c', dependencies: [popup, xfce],
    install: true, install_dir: prefix / get_option('libdir') / 'xfce4/panel/plugins')
  install_data('xfce/gahshomar.desktop', install_dir: prefix / get_option('datadir') / 'xfce4/panel/plugins')
endif

# Run by linux/tests/panels.sh, with the real service on a private bus.
executable('popup-test', 'tests/popup-test.c', dependencies: popup, build_by_default: false)
