import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

// Only extract PS1 disc data into a newly created private staging directory.
// No scripts, applications, links or directory names from the archive are used.
Future<List<File>> unpackDisc(
  Uint8List data,
  Directory target, {
  String? checksum,
}) async {
  final destination = target.path;
  final names = await Isolate.run(() => _unpack(data, destination, checksum));
  return names.map(File.new).toList();
}

List<String> _unpack(Uint8List data, String destination, String? checksum) {
  if (checksum != null && sha256.convert(data).toString() != checksum) {
    throw const FormatException('作者发布包校验失败，已停止安装。');
  }
  try {
    final decoder = ZipDecoder();
    final zip = decoder.decodeBytes(data, verify: true);
    if (zip.files.isEmpty ||
        decoder.directory.fileHeaders.length > 256 ||
        decoder.directory.fileHeaders.length != zip.files.length) {
      throw const FormatException('光盘压缩包条目异常。');
    }
    final records = <String, ArchiveFile>{};
    var size = 0;
    for (final file in zip.files) {
      final key = file.name.replaceAll('\\', '/');
      if (file.isSymbolicLink ||
          key.startsWith('/') ||
          key.contains(':') ||
          key.split('/').contains('..')) {
        throw const FormatException('光盘压缩包包含不安全的文件路径。');
      }
      if (!file.isFile ||
          key.startsWith('__MACOSX/') ||
          path.posix.basename(key).startsWith('._')) {
        continue;
      }
      final ext = path.posix.extension(key).toLowerCase();
      if (!const ['.cue', '.bin', '.iso', '.chd', '.pbp'].contains(ext)) {
        continue;
      }
      final name = path.posix.basename(key);
      size += file.size;
      if (file.size <= 0 ||
          size > 1024 * 1024 * 1024 ||
          (ext == '.cue' && file.size > 131072) ||
          records.containsKey(name.toLowerCase()) ||
          RegExp(
            r'^[. ]|[<>:"|?*\x00-\x1f]|^(con|prn|aux|nul|com[0-9]|lpt[0-9])\.',
            caseSensitive: false,
          ).hasMatch(name)) {
        throw const FormatException('压缩包中的音轨名称或大小异常。');
      }
      records[name.toLowerCase()] = file;
    }
    final cues = records.keys.where((s) => s.endsWith('.cue')).length;
    if (records.isEmpty || cues > 1 || (cues == 0 && records.length != 1)) {
      throw const FormatException('未找到唯一的 PS1 光盘，请在原站选择 PS1 游戏包。');
    }
    final files = <String>[];
    for (final file in records.values) {
      final name = path.posix.basename(file.name.replaceAll('\\', '/'));
      final output = path.join(destination, name);
      final stream = OutputFileStream(output);
      try {
        file.writeContent(stream);
        if (stream.length != file.size) throw const FormatException('光盘文件不完整。');
      } finally {
        stream.closeSync();
      }
      files.add(output);
    }
    return files;
  } on ArchiveException {
    throw const FormatException('ZIP 解压或校验失败，请选择完整的 PS1 游戏包。');
  }
}
