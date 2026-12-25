# LXQt's is Qt: its own popup, on the same service.
lxqt_opt = get_option('lxqt')
if add_languages('cpp', native: false, required: lxqt_opt)
  qt = dependency('qt6', modules: ['Widgets', 'DBus'], version: '>=6.6', required: lxqt_opt)
  lxqt = dependency('lxqt', version: '>=2.0', required: lxqt_opt)
  if qt.found() and lxqt.found() and meson.get_compiler('cpp').has_header('lxqt/ilxqtpanelplugin.h', dependencies: qt, required: lxqt_opt)
    moc = import('qt6').compile_moc(headers: 'month.h', sources: 'plugin.cpp', dependencies: [qt, lxqt])
    shared_module('gahshomar', 'month.cpp', 'plugin.cpp', moc, dependencies: [qt, lxqt],
      override_options: ['cpp_std=c++20'],
      install: true, install_dir: prefix / get_option('libdir') / 'lxqt-panel')
    # Run by linux/tests/panels.sh, as popup-test.
    executable('month-test', 'month.cpp', 'month-test.cpp', import('qt6').compile_moc(headers: 'month.h', dependencies: qt),
      dependencies: dependency('qt6', modules: ['Widgets', 'DBus', 'Test']), override_options: ['cpp_std=c++20'], build_by_default: false)
    install_data('gahshomar.desktop', install_dir: prefix / get_option('datadir') / 'lxqt/lxqt-panel')
  endif
endif
