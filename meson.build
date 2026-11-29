project('radio-sdr', ['c', 'vala'],
  version: '1.1.0',
  meson_version: '>= 0.62.0',
)

gnome = import('gnome')
valac = meson.get_compiler('vala')

# Interface : fenetre.blp -> fenetre.ui, puis embarquée dans une GResource
blueprints = custom_target('blueprints',
  input: files('src/fenetre.blp'),
  output: 'fenetre.ui',
  command: [find_program('blueprint-compiler'), 'compile', '--output', '@OUTPUT@', '@INPUT@'],
)

ressources = gnome.compile_resources('radio-sdr-ressources',
  'radio-sdr.gresource.xml',
  source_dir: 'src',
  dependencies: blueprints,
  c_name: 'radio_sdr',
)

executable('radio-sdr',
  'src/main.vala',
  'src/recepteur.vala',
  'src/fenetre.vala',
  ressources,
  dependencies: [
    dependency('gtk4'),
    dependency('libadwaita-1', version: '>= 1.4'),
    dependency('json-glib-1.0'),
    dependency('gio-2.0'),
    dependency('gio-unix-2.0'),
    valac.find_library('posix'),
    meson.get_compiler('c').find_library('m', required: false),
  ],
  vala_args: ['--gresourcesdir=' + meson.current_build_dir()],
  c_args: ['-w'], # avertissements du C généré par valac
  install: true,
)

