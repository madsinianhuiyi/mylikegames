import 'dart:io';

import 'package:archive/archive.dart' show TarDecoder;
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';
import 'package:path/path.dart' as path;

const common = 'drivers/libretro/libretro-common';
const helpers = [
  'compat/compat_posix_string', 'compat/compat_snprintf',
  'compat/compat_strcasestr', 'compat/compat_strl', 'compat/fopen_utf8',
  'encodings/encoding_utf', 'file/file_path', 'file/file_path_io',
  'streams/file_stream', 'streams/file_stream_transforms',
  'string/stdstring', 'time/rtime', 'vfs/vfs_implementation',
];

// Apply the two save-state fixes to the extracted, checksum-pinned FCEUmm
// sources. Keep the upstream archive and the on-disk state format intact.
void fixMapperState(String name, File file) {
  final String marker;
  final String replacement;
  switch (name) {
    case 'boards/6_8_12_17_561_562.c':
      // Mapper 17 saves its registers but doesn't reapply the bank mapping.
      marker = 'void FFE_Init(CartInfo *info) {';
      replacement = '''static void StateRestore(int version);

void FFE_Init(CartInfo *info) {
    if (info->mapper == 17) GameStateRestore = StateRestore;''';
    case 'boards/208.c':
      // The bank register also controls mirroring on submapper 0. Apply it
      // on writes just as GenMMC3Restore does after loading the register.
      marker = 'EXPREGS[5] = V;';
      replacement = '''EXPREGS[5] = V;
    if (submapper == 0) M208MW(A000B);''';
    default:
      return;
  }
  final source = file.readAsStringSync();
  if (marker.allMatches(source).length != 1) {
    throw StateError('Unexpected FCEUmm source in $name');
  }
  file.writeAsStringSync(source.replaceFirst(marker, replacement));
}

Future<void> main(List<String> arguments) => build(arguments, (input, output) async {
  if (!input.config.buildCodeAssets) return;
  final target = input.config.code.targetOS;
  if (target != OS.macOS && target != OS.windows) {
    throw UnsupportedError('StarArcade supports macOS and Windows');
  }
  final windows = target == OS.windows;
  final archive = input.packageRoot.resolve('fc/vendor/fceumm.tar.gz');
  final checks = input.packageRoot.resolve('fc/checksums.txt');
  output.dependencies.addAll([archive, checks, input.packageRoot.resolve('fc/bridge.h'), input.packageRoot.resolve('desktop/multi.h')]);
  final packed = File.fromUri(archive).readAsBytesSync();
  final digest = sha256.convert(packed).toString();
  if (!File.fromUri(checks).readAsLinesSync().contains('$digest  vendor/fceumm.tar.gz')) {
    throw StateError('FCEUmm checksum mismatch');
  }
  final sourceRoot = input.outputDirectory.resolve('core/');
  final sources = <String>[];
  for (final item in TarDecoder().decodeBytes(gzip.decode(packed))) {
    if (!item.isFile) continue;
    final parts = item.name.split('/');
    if (parts.length < 3 || parts[1] != 'src') continue;
    final name = parts.skip(2).join('/');
    final file = File.fromUri(sourceRoot.resolve(name));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(item.content);
    fixMapperState(name, file);
    if (name.endsWith('.c') && (!name.contains('/') ||
        name.startsWith('boards/') || name.startsWith('input/'))) {
      sources.add(name);
    }
  }
  sources.addAll(['ntsc/nes_ntsc.c', 'drivers/libretro/libretro.c',
    'drivers/libretro/libretro_dipswitch.c', for (final helper in helpers) '$common/$helper.c']);
  sources.sort();
  final root = sourceRoot.toFilePath();
  if (windows) {
    final response = File.fromUri(input.outputDirectory.resolve('sources.rsp'));
    response.writeAsStringSync(sources.map((name) => '"core/$name"').join('\r\n'));
  }
  final builder = CBuilder.library(
    buildModeDefine: false,
    name: 'star_core', assetName: 'bindings.dart',
    sources: [
      'fc/bridge.c', 'desktop/output.c', 'desktop/multi.c',
      if (!windows) for (final name in sources) path.join(root, name),
    ],
    includes: [for (final folder in ['', 'drivers/libretro', '$common/include', 'input', 'boards', 'ntsc']) path.join(root, folder)],
    flags: windows ? ['/utf-8', '/MP', '@sources.rsp'] : ['-framework', 'AudioToolbox'],
    libraries: windows ? ['winmm', 'user32', 'advapi32', 'shell32'] : [],
    std: windows ? 'c11' : 'gnu11',
    defines: {
      '__LIBRETRO__':null, 'PATH_MAX':'1024', 'FCEU_VERSION_NUMERIC':'9900',
      'FRONTEND_SUPPORTS_RGB888':null, 'HAVE_NTSC_FILTER':null,
      if (windows) ...{'INLINE':'__inline', '_CRT_SECURE_NO_WARNINGS':null},
    },
  );
  await builder.run(input: input, output: output);
});
