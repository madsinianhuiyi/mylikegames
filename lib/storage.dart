import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

void replaceFile(File file, List<int> bytes) {
  file.parent.createSync(recursive: true);
  final temp = File('${file.path}.$pid.tmp');
  temp.writeAsBytesSync(bytes, flush: true);
  temp.renameSync(file.path);
}

class Preferences {
  Preferences(Directory root)
    : file = File(path.join(root.path, 'library', 'user.json')) {
    if (!file.existsSync()) return;
    try {
      final data = jsonDecode(file.readAsStringSync());
      favorites.addAll(List<String>.from(data['favorites'] ?? []));
      recent.addAll(List<String>.from(data['recent'] ?? []));
      searches.addAll(List<String>.from(data['searches'] ?? []));
      times.addAll(Map<String, int>.from(data['times'] ?? {}));
      profiles.addAll(Map<String, String>.from(data['profiles'] ?? {}));
      keys.addAll(Map<String, int>.from(data['keys'] ?? {}));
      systems.addAll(Map<String, String>.from(data['systems'] ?? {}));
      local.addAll(Map<String, String>.from(data['local'] ?? {}));
      rewind = [0, 5, 10, 30].contains(data['rewind']) ? data['rewind'] : 10;
      crt = data['crt'] == true;
      raw = data['raw'] == true;
      muted = data['muted'] == true;
      effects = data['effects'] != false;
      turbo = data['turbo'] == true;
    } on Object {
      // Preserve unreadable preferences before allowing any subsequent writes.
      try {
        file.copySync(
          '${file.path}.${DateTime.now().microsecondsSinceEpoch}.bak',
        );
      } on FileSystemException {
        _protected = true;
      }
    }
  }
  final File file;
  bool _protected = false;
  final favorites = <String>{};
  final recent = <String>[], searches = <String>[];
  final times = <String, int>{}, keys = <String, int>{};
  final systems = <String, String>{};
  final profiles = <String, String>{}, local = <String, String>{};
  int rewind = 10;
  bool crt = false, raw = false, muted = false, effects = true, turbo = false;
  String duration(String id) {
    final seconds = times[id] ?? 0;
    if (seconds < 60) return '$seconds 秒';
    if (seconds < 3600) return '${seconds ~/ 60} 分钟';
    return '${seconds ~/ 3600} 小时 ${seconds ~/ 60 % 60} 分钟';
  }

  void remember(List<String> items, String text, int max) {
    if (text.isEmpty) return;
    items
      ..remove(text)
      ..insert(0, text);
    if (items.length > max) items.length = max;
  }

  void save() {
    if (_protected) throw FileSystemException('无法备份旧设置，已保留原文件', file.path);
    replaceFile(
      file,
      utf8.encode(
        jsonEncode({
          'favorites': favorites.toList(),
          'recent': recent,
          'searches': searches,
          'times': times,
          'keys': keys,
          'profiles': profiles,
          'local': local,
          'systems': systems,
          'crt': crt,
          'raw': raw,
          'muted': muted,
          'rewind': rewind,
          'effects': effects,
          'turbo': turbo,
        }),
      ),
    );
  }
}

// STAR0001 uses the original FC frame size. STAR0002 stores the dimensions
// of other systems. Validate the payload and checksum before loading the state.
class Snapshot {
  Snapshot(
    this.digest,
    this.state,
    this.pixels,
    this.frames,
    this.date, {
    this.width = 256,
    this.height = 240,
  });
  final int width, height;
  static const maxSize = 16 * 1024 * 1024, pixelsSize = 256 * 240 * 4;
  static const header = 64;
  final String digest;
  final Uint8List state, pixels;
  final int frames;
  final DateTime date;
  static File slot(Directory root, String id, String name) =>
      File(path.join(root.path, 'states', id, '$name.star'));
  Uint8List encode() {
    final legacy = width == 256 && height == 240;
    final header = legacy ? 64 : 72;
    final pixelsSize = width * height * 4;
    final data = Uint8List(header + pixelsSize + state.length + 32);
    if (!legacy) {
      ByteData.sublistView(data)
        ..setUint32(64, width)
        ..setUint32(68, height);
    }
    data.setAll(
      0,
      ascii.encode(legacy ? 'STAR0001$digest' : 'STAR0002$digest'),
    );
    ByteData.sublistView(data)
      ..setInt64(48, date.millisecondsSinceEpoch)
      ..setInt64(56, frames);
    data.setAll(header, pixels);
    data.setAll(header + pixelsSize, state);
    data.setAll(
      data.length - 32,
      sha256.convert(Uint8List.sublistView(data, 0, data.length - 32)).bytes,
    );
    return data;
  }

  static Snapshot read(File file, String digest, {int? size}) {
    const invalid = FormatException('存档损坏或与当前游戏版本不符');
    final length = file.lengthSync();
    if (length < 101 || length > maxSize + 1024 * 1024 * 4 + 104) throw invalid;
    final data = file.readAsBytesSync();
    if (data.length != length) throw invalid;
    final tag = ascii.decode(data.sublist(0, 48), allowInvalid: true);
    final legacy = tag == 'STAR0001$digest';
    if (!legacy && (tag != 'STAR0002$digest' || length < 109)) throw invalid;
    final header = legacy ? 64 : 72;
    final info = ByteData.sublistView(data);
    final width = legacy ? 256 : info.getUint32(64);
    final height = legacy ? 240 : info.getUint32(68);
    if (width < 1 || width > 1024 || height < 1 || height > 1024) throw invalid;
    final pixelsSize = width * height * 4;
    final n = length - header - pixelsSize - 32;
    if (n <= 0 ||
        n > maxSize ||
        (size != null && size != n) ||
        sha256.convert(Uint8List.sublistView(data, 0, length - 32)) !=
            Digest(data.sublist(length - 32))) {
      throw invalid;
    }
    final ms = info.getInt64(48), frames = info.getInt64(56);
    if (ms < 0 || ms > 8640000000000000 || frames < 0) throw invalid;
    return Snapshot(
      digest,
      Uint8List.sublistView(data, header + pixelsSize, length - 32),
      Uint8List.sublistView(data, header, header + pixelsSize),
      frames,
      DateTime.fromMillisecondsSinceEpoch(ms),
      width: width,
      height: height,
    );
  }

  // Encode the small preview without decoding any external image data.
  late final Uint8List thumbnail = _png();
  Uint8List _png() {
    final out = BytesBuilder(copy: false)
      ..add([137, 80, 78, 71, 13, 10, 26, 10]);
    void number(int n) =>
        out.add((ByteData(4)..setUint32(0, n)).buffer.asUint8List());
    void chunk(String type, List<int> bytes) {
      number(bytes.length);
      final data = Uint8List.fromList([...ascii.encode(type), ...bytes]);
      out.add(data);
      number(getCrc32(data));
    }

    chunk('IHDR', [
      0,
      0,
      width >> 8,
      width & 255,
      0,
      0,
      height >> 8,
      height & 255,
      8,
      2,
      0,
      0,
      0,
    ]);
    final raw = Uint8List(height * (width * 3 + 1));
    int j = 0;
    for (int i = 0; i < pixels.length; i += 4) {
      if (i % (width * 4) == 0) j++;
      raw[j++] = pixels[i + 2];
      raw[j++] = pixels[i + 1];
      raw[j++] = pixels[i];
    }
    chunk('IDAT', zlib.encode(raw));
    chunk('IEND', []);
    return out.takeBytes();
  }
}
