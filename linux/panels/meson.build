# The panel applets written in C and C++. Each is built when its panel's library is there:
#   meson setup build linux/panels --prefix=/usr && meson install -C build
project('gahshomar-panels', 'c', version: '6.0.0', license: 'MIT', meson_version: '>=0.60',
  default_options: ['c_std=gnu11', 'warning_level=2', 'buildtype=release'])
fs = import('fs')
# GTK's own idiom casts callbacks that take fewer arguments.
add_project_arguments('-Wno-unused-parameter', '-Wno-cast-function-type', language: 'c')

popup = declare_dependency(sources: files('gahshomar-popup.c'), include_directories: '.',
  dependencies: [dependency('gtk+-3.0', version: '>=3.22'), dependency('json-glib-1.0', version: '>=1.6')])
date = declare_dependency(sources: files('gahshomar-date.c'), dependencies: popup)
prefix = get_option('prefix')

# xfce_panel_plugin_popup_window came with 4.18.
xfce = dependency('libxfce4panel-2.0', version: '>=4.18', required: get_option('xfce'))
if xfce.found()
  shared_module('gahshomar', 'xfce/plugin.c', dependencies: [date, xfce],
    install: true, install_dir: prefix / get_option('libdir') / 'xfce4/panel/plugins')
  install_data('xfce/gahshomar.desktop', install_dir: prefix / get_option('datadir') / 'xfce4/panel/plugins')
endif

mate = dependency('libmatepanelapplet-4.0', version: '>=1.24', required: get_option('mate'))
if mate.found()
  mate_dir = prefix / get_option('libdir') / 'mate-panel'
  applet = shared_module('gahshomar-applet', 'mate/applet.c', dependencies: [date, mate],
    install: true, install_dir: mate_dir)
  configure_file(input: 'mate/org.gahshomar.Gahshomar.mate-panel-applet.in',
    output: 'org.gahshomar.Gahshomar.mate-panel-applet',
    configuration: {'LOCATION': mate_dir / fs.name(applet.full_path())},
    install_dir: prefix / get_option('datadir') / 'mate-panel/applets')
endif

budgie = dependency('budgie-3.0', required: get_option('budgie'))
if budgie.found()
  budgie_dir = prefix / get_option('libdir') / 'budgie-desktop/plugins/org.gahshomar.Gahshomar'
  shared_module('gahshomar-applet-budgie', 'budgie/applet.c', dependencies: [date, budgie],
    install: true, install_dir: budgie_dir)
  install_data('budgie/Gahshomar.plugin', install_dir: budgie_dir)
endif

subdir('lxqt')

# Run by linux/tests/panels.sh, with the real service on a private bus.
executable('popup-test', 'tests/popup-test.c', dependencies: popup, build_by_default: false)
