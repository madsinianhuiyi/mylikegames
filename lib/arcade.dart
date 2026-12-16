import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

typedef ArcadeParts = Map<String, Set<int>>;

/// Metadata only. The required CRCs are read from the packaged core's driver
/// tables and grouped by game, parent set and system BIOS.
class ArcadeTitle {
  ArcadeTitle(Map<String, dynamic> data)
    : title = data['title'],
      original = data['original'],
      genre = data['genre'],
      year = data['year'],
      maker = data['maker'] ?? '',
      _storeId = data['storeId'],
      graphicsNote = data['graphicsNote'] == true,
      soundNote = data['soundNote'] == true,
      steam = data['steam'],
      dlc = data['dlc'],
      aliases = List<String>.from(data['aliases']),
      mame = _parseSets(data['sets'] as Map),
      fbneo = _parseSets(data['fbneo'] as Map? ?? const {}) {
    if ((sets.isEmpty
            ? (_storeId == null || steam == null)
            : _storeId != null) ||
        (steam != null && steam! <= 0) ||
        (dlc != null && (steam == null || dlc! <= 0)) ||
        [...mame.entries, ...fbneo.entries].any(
          (s) =>
              s.value.isEmpty ||
              s.value.keys.last != s.key ||
              s.value.values.any((v) => v.isEmpty) ||
              s.value.keys.any((k) => !RegExp(r'^[a-z0-9_]+$').hasMatch(k)),
        )) {
      throw const FormatException('街机版本资料不完整');
    }
  }
  final String title, original, genre, year, maker;
  final String? _storeId;
  final bool soundNote, graphicsNote;
  final int? steam, dlc;
  int? get storePage => dlc ?? steam;

  // Steam store appdetails platforms.mac, checked for all 71 base applications.
  // Add-on pages are never install/launch targets.
  static const _macApps = {
    2011900,
    2022880,
    2022910,
    2022920,
    2022990,
    2023000,
    2023010,
    2023170,
    2023180,
    2023200,
    2237190,
    2237200,
  };
  bool steamSupports(String platform) =>
      steam != null &&
      (platform == 'windows' ||
          (platform == 'macos' && _macApps.contains(steam)));
  bool get steamOnDevice => steamSupports(Platform.operatingSystem);
  final List<String> aliases;
  static Map<String, ArcadeParts> _parseSets(Map rows) => {
    for (final set in rows.entries)
      set.key as String: {
        for (final group in (set.value as Map).entries)
          group.key as String: {
            for (final crc in group.value as List) int.parse(crc, radix: 16),
          },
      },
  };
  final Map<String, ArcadeParts> mame, fbneo;
  late final Map<String, ArcadeParts> sets = {
    ...mame,
    for (final entry in fbneo.entries)
      if (!mame.containsKey(entry.key)) entry.key: entry.value,
  };

  // FBNeo renamed the V202CN driver. Normalize the managed copy only.
  static String driverId(String name) => name == 'kovassg' ? 'kovshxas' : name;
  Set<String> packages(String key) => {
    ...?mame[key]?.keys,
    ...?fbneo[key]?.keys,
  };
  String coreLabel(String key) => [
    if (mame.containsKey(key)) 'MAME 2003-Plus',
    if (fbneo.containsKey(key)) 'FBNeo',
  ].join(' / ');

  String get id => canImport ? sets.keys.first : 'store-$_storeId';
  bool get canImport => sets.isNotEmpty;
  bool get free =>
      (steam == 1515950 && id == '1943') ||
      (steam == 1755910 && id == 'sonson');
  bool get needsDlc => dlc != null;
  String get edition => switch (steam) {
    3417140 => 'IGS 经典街机合集',
    885150 => 'Capcom Beat ’Em Up Bundle',
    1515950 => 'Capcom Arcade Stadium',
    1755910 => 'Capcom Arcade 2nd Stadium',
    586200 => '街头霸王 30 周年合集',
    999660 => '侍魂 NEOGEO 合集',
    2634890 => 'MARVEL vs. CAPCOM 格斗合集',
    229480 => '龙与地下城 · 秘影历代记',
    702120 => '拳皇 97 全球对决',
    222420 => '拳皇 98 终极之战 最终版',
    222440 => '拳皇 2002 无限之战',
    1685750 => 'Capcom Fighting Collection',
    2400430 => 'Capcom Fighting Collection 2',
    865940 => 'SNK 40 周年合集',
    1018000 => '科乐美街机经典周年合集',
    1018020 => '魂斗罗周年合集',
    1659600 => '忍者神龟 · The Cowabunga Collection',
    314150 => '双截龙三部曲',
    3454980 => '真人快打 · 传奇合集',
    407600 => 'Raiden Legacy · 雷电合集',
    1638330 => 'Darius Cozmic Collection Arcade',
    1640160 => 'G-Darius HD',
    2478020 => 'Ray’z Arcade Chronology',
    3099790 => 'Operation Night Strikers',
    928390 => 'R-Type Dimensions EX',
    1884300 => 'Deathsmiles I・II',
    464450 => 'DoDonPachi Resurrection',
    1287030 => 'Bubble Bobble 4 Friends · 收录初代街机版',
    3107890 => 'Snow Bros. Special · 周年版',
    _ => title,
  };
  static const _makerNames = {
    '卡普空': ['Capcom', '卡普康', '嘉富康'],
    '科乐美': ['Konami', '科樂美', '科纳米'],
    '世嘉': ['Sega'],
    '南梦宫': ['Namco', '南夢宮', '南梦宫万代', '万代南梦宫'],
    '太东': ['Taito', '太東'],
    'SNK': ['新日本企划'],
    'IGS': ['鈊象', '鈊象电子'],
    '彩京': ['Psikyo'],
    '东亚企划': ['Toaplan', '东亚计划'],
    '任天堂': ['Nintendo'],
    'Technōs': ['Technos'],
    '西武开发': ['Seibu', 'Seibu Kaihatsu'],
    'Irem': ['艾雷姆'],
    'Data East': ['DECO', '数据东部'],
  };
  List<String> get makerNames => [maker, ...?_makerNames[maker]];
  static final _spaces = RegExp(r'\s+');
  static final _punctuation = RegExp(r'[^a-z0-9㐀-鿿]');
  static String _clean(String s) => s
      .toLowerCase()
      .replaceAll('ⅲ', '3')
      .replaceAll('ⅱ', '2')
      .replaceAll(_punctuation, '');
  late final _terms = [
    title,
    original,
    ...aliases,
    ...makerNames,
    genre,
    if (sets.values.any((parts) => parts.containsKey('neogeo'))) 'Neo Geo',
    for (final k in sets.keys) '$k.zip',
  ].map(_clean).toList();
  bool matches(String query) {
    if (query.trim().isEmpty) return true;
    final word = query.trim().toLowerCase();
    if (word.endsWith('.zip')) {
      return sets.containsKey(driverId(word.substring(0, word.length - 4)));
    }
    final value = _clean(query);
    if (value.isEmpty) return false;
    if (_terms.any((term) => term.contains(value))) return true;
    if (!_spaces.hasMatch(word)) return false;
    final words = word.split(_spaces).map(_clean).where((t) => t.isNotEmpty);
    return words.length > 1 &&
        words.every((word) => _terms.any((term) => term.contains(word)));
  }
}

class ArcadeCache {
  const ArcadeCache(this.root);
  final Directory root;
  Directory get base => Directory(path.join(root.path, 'classic-arcade'));
  bool owns(String digest, String source) {
    return RegExp(r'^[0-9A-F]{40}$').hasMatch(digest) &&
        path.equals(path.dirname(source), path.join(base.path, digest)) &&
        RegExp(r'^[a-z0-9_]+\.zip$').hasMatch(path.basename(source));
  }

  Future<void> remove(String digest, String source) async {
    if (!owns(digest, source)) throw const FormatException('仅能移除游戏厅导入的副本');
    final folder = Directory(path.dirname(source));
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  /// Copies only files explicitly selected for the chosen driver. The
  /// companion ZIPs must remain beside the game across sandbox restarts.
  Future<({String digest, String source})> install(
    ArcadeTitle game,
    String id,
    List<File> files,
  ) async {
    final requirements = game.packages(id);
    if (requirements.isEmpty) throw const FormatException('不支持的街机版本');
    final selected = <String, File>{};
    for (final file in files) {
      final name = path.basename(file.path).toLowerCase();
      final key = ArcadeTitle.driverId(path.basenameWithoutExtension(name));
      if (path.extension(name) != '.zip' ||
          !requirements.contains(key) ||
          selected.containsKey(key)) {
        throw FormatException('请选择 $id.zip 和对应的配套 ZIP。请不要选择无关文件或改名。');
      }
      selected[key] = file;
    }
    if (!selected.containsKey(id)) throw FormatException('请选中 $id.zip');
    await base.create(recursive: true);
    final tmp = await base.createTemp('import-');
    try {
      var total = 0;
      for (final entry in selected.entries) {
        final length = await entry.value.length();
        total += length;
        if (length < 22 ||
            length > 256 * 1024 * 1024 ||
            total > 512 * 1024 * 1024 ||
            await FileSystemEntity.isLink(entry.value.path)) {
          throw const FormatException('请选择有效的原始街机 ZIP 文件。');
        }
        await entry.value.copy(path.join(tmp.path, '${entry.key}.zip'));
      }
      final location = tmp.path;
      final keys = selected.keys.toList();
      final mame = game.mame[id], fbneo = game.fbneo[id];
      final match = await Isolate.run(
        () => _verify(location, id, keys, mame, fbneo),
      );
      final digest = match.digest;
      final target = Directory(path.join(base.path, digest));
      if (await target.exists()) {
        // Only reuse a previously checked, byte-identical installation.
        final previousKeys = requirements
            .where(
              (key) => File(path.join(target.path, '$key.zip')).existsSync(),
            )
            .toList();
        final previous = await Isolate.run(
          () => _verify(target.path, id, previousKeys, mame, fbneo),
        );
        if (previous != match) {
          throw const FormatException('已导入的副本发生变化，请先移除旧副本。');
        }
      } else {
        if (match.fbneo) {
          await File(path.join(tmp.path, '.fbneo')).create();
        }
        await tmp.rename(target.path);
      }
      return (digest: digest, source: path.join(target.path, '$id.zip'));
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  }
}

({String digest, bool fbneo}) _verify(
  String directory,
  String id,
  List<String> keys,
  ArcadeParts? mame,
  ArcadeParts? fbneo,
) {
  final checks = <String, Set<int>>{};
  String? digest;
  for (final key in keys) {
    final data = File(path.join(directory, '$key.zip')).readAsBytesSync();
    if (key == id) digest = sha1.convert(data).toString().toUpperCase();
    try {
      final decoder = ZipDecoder();
      final archive = decoder.decodeBytes(data, verify: true);
      if (archive.files.isEmpty ||
          archive.files.length >= 512 ||
          decoder.directory.fileHeaders.length != archive.files.length) {
        throw const FormatException('压缩包目录异常');
      }
      final chips = checks[key] = <int>{};
      var size = 0;
      for (final file in archive.files) {
        if (!file.isFile) continue;
        size += file.size;
        if (file.isSymbolicLink ||
            file.name.contains(RegExp(r'[/\\:]')) ||
            file.size > 64 * 1024 * 1024 ||
            size > 384 * 1024 * 1024) {
          throw FormatException('$key.zip 需为原始的平铺式街机包。');
        }
        // Read each entry so the decoder actually verifies its CRC.
        if (file.crc32 == null || file.readBytes()?.length != file.size) {
          throw FormatException('$key.zip 校验失败，请检查文件完整性。');
        }
        chips.add(file.crc32!);
      }
    } on ArchiveException {
      throw FormatException('$key.zip 无法读取，请检查文件完整性。');
    }
  }

  // Parents can supply shared data, never the child-specific chips. Check
  // each complete profile independently so mismatched sets cannot be mixed.
  List<String>? missing;
  for (final profile in [mame, fbneo]) {
    if (profile == null || !checks[id]!.containsAll(profile[id]!)) continue;
    final available = <int>{};
    final gaps = <String>[];
    for (final part in profile.entries.toList().reversed) {
      available.addAll(checks[part.key] ?? const <int>{});
      if (!available.containsAll(part.value)) gaps.add('${part.key}.zip');
    }
    if (gaps.isEmpty) {
      return (digest: digest!, fbneo: identical(profile, fbneo));
    }
    if (missing == null || gaps.length < missing.length) missing = gaps;
  }
  if (missing != null) {
    throw FormatException(
      '缺少配套数据或版本不符。请一起选择 $id.zip 和 ${missing.reversed.join('、')}，或使用完整独立包。',
    );
  }
  final cores = [
    if (mame != null) 'MAME 2003-Plus',
    if (fbneo != null) 'FBNeo',
  ].join(' / ');
  throw FormatException('$id.zip 与 $cores 的这个版本不匹配，请核对原版文件。');
}

typedef ArcadeCandidate = ({String id, ArcadeTitle game, List<File> files});

/// Only examine names in the selected folder and its immediate roms subfolder.
/// Do not follow links or extract a collection over the user's own files.
class ArcadeFolder {
  const ArcadeFolder(this.candidates, this.ignored);
  final List<ArcadeCandidate> candidates;
  final List<String> ignored;

  static Future<ArcadeFolder> scan(
    Directory folder,
    List<ArcadeTitle> games,
  ) async {
    final byId = {
      for (final game in games)
        for (final id in game.sets.keys) id: game,
    };
    final files = <String, File>{};
    final duplicates = <String>{};
    final ignored = <String>[];
    Future<void> visit(Directory dir, bool root) async {
      await for (final item in dir.list(followLinks: false)) {
        final name = path.basename(item.path).toLowerCase();
        if (root && item is Directory && name == 'roms') {
          await visit(item, false);
        }
        if (item is! File || !name.endsWith('.zip') || name.startsWith('.')) {
          continue;
        }
        final key = ArcadeTitle.driverId(path.basenameWithoutExtension(name));
        if (files.containsKey(key)) duplicates.add(key);
        files[key] = item;
      }
    }

    await visit(folder, true);
    for (final key in duplicates) {
      files.remove(key);
      ignored.add('$key.zip（同名重复）');
    }
    final used = <String>{};
    final matches = <ArcadeCandidate>[];
    for (final id in files.keys.toList()..sort()) {
      final game = byId[id];
      if (game == null) continue;
      final keys = game.packages(id).where(files.containsKey);
      used.addAll(keys);
      matches.add((
        id: id,
        game: game,
        files: [for (final key in keys) files[key]!],
      ));
    }
    ignored.addAll(
      files.keys.where((k) => !used.contains(k)).map((k) => '$k.zip'),
    );
    return ArcadeFolder(matches, ignored);
  }
}
