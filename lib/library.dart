import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder, getCrc32;
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as path;

import 'arcade.dart';
import 'ps1_titles.dart';

const assets = 'fc/assets/';
const demoFile = 'Rainfall (Europe).nes';
const demoHash = '74AEDF37460036B4AA0834E1D417AAFBC2A3CEA2';
const maxRom = 16 * 1024 * 1024;

typedef Json = Map<String, dynamic>;

final _punctuation = RegExp(r'[^a-z0-9㐀-鿿]');
String normalize(String text) =>
    text.toLowerCase().replaceAll(_punctuation, '');

enum GameSystem {
  fc('FC', ''),
  sfc('SFC', 'snes9x'),
  gb('GB', 'mgba'),
  gba('GBA', 'mgba'),
  md('MD', 'genesis_plus_gx'),
  arcade('街机', 'mame2003_plus'),
  ps1('PS1', 'pcsx_rearmed');

  const GameSystem(this.label, this.core);
  final String label, core;
  bool get handheld => this == gb || this == gba;
}

class Game {
  Game(Json data, [Json? info])
    : title = data['title'],
      source = data['page'] == null ? null : GameSource(data),
      file = data['file'],
      digest = data['digest'],
      cover = data['cover'],
      preview = data['preview'],
      system = GameSystem.values.byName(data['system'] ?? 'fc'),
      driver = data['driver'],
      fbneo = data['fbneo'] == true,
      dependencies = Map<String, String>.from(data['dependencies'] ?? {}),
      featured = data['requested'] == true,
      suggestion = data['suggestedProfile'],
      genre = info?['genre'] ?? '其他',
      coop = info?['players'] == 2,
      version = info?['version'] ?? '',
      exact = data['exactCheatMatch'] == true,
      aliases = List<String>.from(info?['names'] ?? []);
  final String genre, version;
  final GameSource? source;
  final GameSystem system;
  final String? driver;
  final bool fbneo;
  final Map<String, String> dependencies;
  final bool coop, exact;
  final List<String> aliases;
  late final terms = [
    title,
    ...aliases,
    file,
    system.label,
  ].map(normalize).toList();
  int rank(String term) {
    if (term.isEmpty || terms.first == term) return 0;
    if (terms.contains(term)) return 1;
    if (terms.first.startsWith(term)) return 2;
    if (terms.any((word) => word.startsWith(term))) return 3;
    if (terms.any((word) => word.contains(term))) return 4;
    return -1;
  }

  final String title, file, digest, cover, preview;
  final bool featured;
  final String? suggestion;
}

class GameSource {
  GameSource(Json item)
    : page = Uri.parse(item['page']),
      url = item['url'] == null ? null : Uri.parse(item['url']),
      key = item['key'],
      size = item['size'],
      gitHash = item['git'],
      releaseHash = item['sha256'],
      chips = List<String>.from(item['chips'] ?? []),
      author = item['author'],
      original = item['original'],
      license = item['license'],
      note = item['note'] {
    if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(key) ||
        !RegExp(r'^[0-9A-F]{40}$').hasMatch(item['digest']) ||
        !RegExp(
          r'^[a-z0-9_-]+\.(gb|gba|md|zip|psx|cue)$',
        ).hasMatch(item['file']) ||
        page.scheme != 'https' ||
        page.userInfo.isNotEmpty ||
        page.hasPort ||
        !(page.host == 'github.com' ||
            page.host == 'www.mamedev.org' ||
            page.host.endsWith('.itch.io'))) {
      throw const FormatException('无效的游戏来源');
    }
    final link = url;
    if (link == null) return;
    final parts = link.pathSegments;
    final raw =
        !isRelease &&
        link.host == 'raw.githubusercontent.com' &&
        parts.length >= 4 &&
        RegExp(r'^[a-f0-9]{40}$').hasMatch(parts[2]) &&
        RegExp(r'^[a-f0-9]{40}$').hasMatch(gitHash ?? '') &&
        page.host == 'github.com' &&
        page.pathSegments.join('/') ==
            [parts[0], parts[1], 'blob', ...parts.skip(2)].join('/') &&
        ['gb', 'gba', 'md', 'ps1'].contains(item['system']) &&
        (item['system'] == 'gb') == item['file'].endsWith('.gb') &&
        (item['system'] != 'gb' ||
            (parts.last.endsWith('.gb') &&
                size != null &&
                size! >= 32768 &&
                size! <= 8 * 1024 * 1024 &&
                size! % 16384 == 0)) &&
        !item['file'].endsWith('.cue');
    final release =
        isRelease &&
        link.host == 'github.com' &&
        item['system'] == 'ps1' &&
        item['file'].endsWith('.cue') &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(releaseHash!) &&
        parts.length == 6 &&
        parts[2] == 'releases' &&
        parts[3] == 'download' &&
        parts.last.toLowerCase().endsWith('.zip') &&
        page ==
            Uri.https(
              'github.com',
              '${parts[0]}/${parts[1]}/releases/tag/${parts[4]}',
            );
    if ((!raw && !release) ||
        size == null ||
        size! <= 0 ||
        size! > (isRelease ? 96 : 32) * 1024 * 1024 ||
        link.scheme != 'https' ||
        link.userInfo.isNotEmpty ||
        link.hasPort ||
        link.hasQuery ||
        link.hasFragment ||
        parts.any((p) => p.isEmpty || p.contains('/') || p.contains(r'\'))) {
      throw const FormatException('游戏下载地址或校验信息无效');
    }
  }
  bool get isRelease => releaseHash != null;
  final String? releaseHash;
  final Uri page;
  final Uri? url;
  final String key, author, original;
  final String? license, gitHash, note;
  final int? size;
  final List<String> chips;
  String get sizeText => size == null
      ? ''
      : size! < 1048576
      ? '${(size! / 1024).ceil()} KB'
      : '${(size! / 1048576).toStringAsFixed(1)} MB';
}

class Profile {
  const Profile(this.title, this.hashes, this.cheats);
  Profile.fromJson(Json data)
    : title = data['title'],
      hashes = List<String>.from(data['hashes']),
      cheats = {
        for (final Json item in data['cheats'])
          item['code'] as String: item['title'] as String,
      };
  final String title;
  final List<String> hashes;
  final Map<String, String> cheats;
}

class Library {
  Library(
    this.games,
    this.profiles, [
    this.online = const [],
    this.classics = const [],
  ]);
  final List<Game> games;
  final List<Game> online;
  final List<ArcadeTitle> classics;
  late final classicFiles = {
    for (final game in classics)
      for (final id in game.sets.keys) '$id.zip': game,
  };
  final List<Profile> profiles;

  static Future<Library> load() async {
    Future<List<Json>> read(String file) async {
      final bytes = await rootBundle.load('$assets$file.json');
      return (jsonDecode(utf8.decode(Uint8List.sublistView(bytes))) as List)
          .cast<Json>();
    }

    final index =
        jsonDecode(
              utf8.decode(
                Uint8List.sublistView(
                  await rootBundle.load('assets/discovery.json'),
                ),
              ),
            )
            as Json;
    final games = (await read(
      'games',
    )).map((item) => Game(item, index[item['digest']])).toList();
    games.addAll((await read('platforms')).map((row) => Game(row, row)));
    final profiles = (await read('cheats')).map(Profile.fromJson).toList();
    if (games.isEmpty ||
        games.map((game) => game.digest).toSet().length != games.length) {
      throw const FormatException('游戏目录不完整');
    }
    final online = <Game>[];
    try {
      final bytes = await rootBundle.load('assets/online.json');
      final list =
          jsonDecode(utf8.decode(Uint8List.sublistView(bytes))) as List;
      final seen = games.map((g) => g.digest).toSet();
      for (final Json entry in list) {
        final g = Game(entry, entry);
        if (g.source != null && seen.add(g.digest)) online.add(g);
      }
    } on FormatException {
      // Invalid remote metadata cannot disable the offline game library.
      online.clear();
    }
    final metadata = await rootBundle.load('assets/arcade_classics.json');
    final classics =
        (jsonDecode(utf8.decode(Uint8List.sublistView(metadata))) as List)
            .cast<Json>()
            .map(ArcadeTitle.new)
            .toList();
    return Library(games, profiles, online, classics);
  }

  List<Game> search(String query, bool featured) {
    final term = normalize(query);
    final ranked = List.generate(5, (_) => <Game>[]);
    for (final game in games) {
      if (featured && !game.featured) continue;
      final rank = game.rank(term);
      if (rank >= 0) ranked[rank].add(game);
    }
    return ranked.expand((group) => group).toList();
  }

  Future<Cartridge> bundled([Game? entry]) async {
    if (entry?.source != null) throw const FormatException('请先下载游戏');
    final file = entry?.file ?? demoFile;
    final bytes = Uint8List.sublistView(await rootBundle.load('$assets$file'));
    if (entry != null && entry.system != GameSystem.fc) {
      final digest = _digest(bytes);
      if (digest != entry.digest) throw const FormatException('内置游戏校验失败');
      final companions = <String, Uint8List>{};
      for (final dependency in entry.dependencies.entries) {
        final name = path.posix.basename(dependency.key);
        if (entry.system != GameSystem.arcade ||
            !RegExp(r'^[a-z0-9_]+\.zip$').hasMatch(name)) {
          throw const FormatException('内置街机配套文件无效');
        }
        final data = Uint8List.sublistView(
          await rootBundle.load('$assets${dependency.key}'),
        );
        if (_digest(data) != dependency.value) {
          throw const FormatException('内置街机配套文件校验失败');
        }
        companions[name] = data;
      }
      return Cartridge(
        entry.driver ?? path.posix.basename(file),
        entry.title,
        digest,
        bytes,
        null,
        null,
        system: entry.system,
        fbneo: entry.fbneo,
        companions: companions,
      );
    }
    return decode(
      path.posix.basename(file),
      bytes,
      expected: entry?.digest ?? demoHash,
    );
  }

  Cartridge checkedFile(String name, Uint8List bytes) => _raw(name, bytes);

  static String _digest(List<int> data) =>
      sha1.convert(data).toString().toUpperCase();

  static const extensions = [
    'nes',
    'zip',
    'sfc',
    'smc',
    'gb',
    'gba',
    'md',
    'gen',
    'bin',
    'cue',
    'chd',
    'pbp',
    'iso',
    'psx',
    'ps-exe',
    'exe',
  ];

  static bool _sega(Uint8List bytes) =>
      bytes.length >= 512 &&
      ByteData.sublistView(bytes).getUint32(256) == 0x53454741;

  Future<Cartridge> local(String location) async {
    final file = File(location).absolute;
    final name = path.basename(file.path);
    final ext = path.extension(name).toLowerCase();
    if (ext.isEmpty || !extensions.contains(ext.substring(1))) {
      throw const FormatException('不支持的文件类型，请选择游戏文件或街机 ZIP');
    }
    final length = await file.length();
    if (length <= 0 || length > 2 * 1024 * 1024 * 1024) {
      throw const FormatException('文件为空或超过 2 GB');
    }
    if (['.chd', '.cue', '.pbp', '.iso', '.bin'].contains(ext)) {
      final header = await file.openRead(0, length.clamp(0, 512)).first;
      if (ext != '.bin' || !_sega(Uint8List.fromList(header))) {
        final hashes = <String>[];
        if (ext == '.cue') {
          if (length > 128 * 1024) throw const FormatException('CUE 文件异常');
          final lines = await file.readAsLines();
          for (final line in lines) {
            if (!RegExp(r'^\s*FILE\b', caseSensitive: false).hasMatch(line)) {
              continue;
            }
            final match = RegExp(
              r'^\s*FILE\s+(?:"([^"]+)"|(\S+))\s+BINARY\s*$',
              caseSensitive: false,
            ).firstMatch(line);
            final track = match?[1] ?? match?[2] ?? '';
            if (!track.toLowerCase().endsWith('.bin') ||
                track.contains(RegExp(r'[/\\:]')) ||
                hashes.length >= 99) {
              throw const FormatException('请选择与 BIN 音轨放在同一目录的 CUE');
            }
            final bin = File(path.join(file.parent.path, track));
            if (!await bin.exists() ||
                await FileSystemEntity.isLink(bin.path) ||
                await bin.length() > 1024 * 1024 * 1024) {
              throw const FormatException('找不到有效的 BIN 音轨，请检查 CUE 目录');
            }
            hashes.add((await sha1.bind(bin.openRead()).first).toString());
          }
          if (hashes.isEmpty) throw const FormatException('CUE 缺少 BIN 音轨');
        } else if (length < 32768 ||
            (ext == '.chd' && !latin1.decode(header).startsWith('MComprHD')) ||
            (ext == '.pbp' && !latin1.decode(header).startsWith('\x00PBP')) ||
            (ext == '.bin' &&
                !latin1.decode(header).startsWith('\x00\xff\xff\xff'))) {
          throw const FormatException('无法识别 PS1 镜像或 MD 卡带');
        }
        final hash = await sha1.bind(file.openRead()).first;
        final id = hashes.isEmpty
            ? hash.toString().toUpperCase()
            : _digest(ascii.encode('$hash${hashes.join()}'));
        return Cartridge(
          name,
          identifyPs1(name)?.title ?? path.basenameWithoutExtension(name),
          id,
          Uint8List(0),
          null,
          null,
          system: GameSystem.ps1,
          sourcePath: file.path,
        );
      }
    }
    if (length > (ext == '.zip' ? 256 : 64) * 1024 * 1024) {
      throw const FormatException('游戏超过容量限制');
    }
    final bytes = await file.readAsBytes();
    if (ext != '.zip') return _raw(name, bytes);
    final archive = ZipDecoder().decodeBytes(bytes);
    final files = archive.files
        .where(
          (i) =>
              i.isFile &&
              !i.isSymbolicLink &&
              !i.name.startsWith('__MACOSX/') &&
              !path.posix.basename(i.name).startsWith('._'),
        )
        .toList();
    final roms = files
        .where(
          (item) => const [
            '.nes',
            '.sfc',
            '.smc',
            '.gb',
            '.gba',
            '.md',
            '.gen',
            '.psx',
          ].contains(path.posix.extension(item.name).toLowerCase()),
        )
        .toList();
    if (roms.isEmpty &&
        files.length == 1 &&
        path.posix.extension(files.single.name).toLowerCase() == '.bin' &&
        files.single.size <= 16 * 1024 * 1024 &&
        _sega(files.single.content)) {
      roms.add(files.single);
    }
    if (roms.isEmpty &&
        files.isNotEmpty &&
        files.length < 512 &&
        files.every(
          (i) =>
              i.size <= 64 * 1024 * 1024 && !i.name.contains(RegExp(r'[/\\:]')),
        ) &&
        files.any(
          (i) => i.size >= 256 && !i.name.toLowerCase().endsWith('.txt'),
        ) &&
        RegExp(
          r'^[a-zA-Z0-9_+-]+\.zip$',
          caseSensitive: false,
        ).hasMatch(name)) {
      final title = classicFiles[name.toLowerCase()];
      final key = path.basenameWithoutExtension(name).toLowerCase();
      final fb = title?.fbneo[key];
      final mame = title?.mame[key];
      final chips = files.map((f) => f.crc32).toSet();
      final useFbneo =
          fb != null &&
          (mame == null ||
              (chips.containsAll(fb[key]!) && !chips.containsAll(mame[key]!)) ||
              await File(path.join(file.parent.path, '.fbneo')).exists());
      return Cartridge(
        name,
        title?.title ?? path.basenameWithoutExtension(name),
        _digest(bytes),
        Uint8List(0),
        null,
        null,
        system: GameSystem.arcade,
        fbneo: useFbneo,
        sourcePath: file.path,
      );
    }
    if (roms.length != 1 || roms.single.size > 64 * 1024 * 1024) {
      throw const FormatException('请选择单张卡带压缩包或保留原名的街机 ZIP');
    }
    final rom = roms.single;
    final data = rom.content;
    if (data.length != rom.size || getCrc32(data) != rom.crc32) {
      throw const FormatException('ZIP 文件校验失败');
    }
    return _raw(path.posix.basename(rom.name), data);
  }

  Cartridge _raw(String name, Uint8List data) {
    final ext = path.extension(name).toLowerCase();
    final system = switch (ext) {
      '.nes' => GameSystem.fc,
      '.sfc' || '.smc' => GameSystem.sfc,
      '.gb' => GameSystem.gb,
      '.gba' => GameSystem.gba,
      '.gen' || '.md' || '.bin' => GameSystem.md,
      '.exe' || '.psx' || '.ps-exe' => GameSystem.ps1,
      _ => throw const FormatException('不支持该文件'),
    };
    if (system == GameSystem.fc) return decode(name, data);
    final valid = switch (system) {
      GameSystem.gb =>
        data.length >= 32768 &&
            data.length <= 8 * 1024 * 1024 &&
            data.length % 16384 == 0 &&
            ByteData.sublistView(data).getUint32(0x104) == 0xceed6666,
      GameSystem.gba =>
        data.length >= 192 &&
            data[178] == 0x96 &&
            data.length <= 32 * 1024 * 1024,
      GameSystem.md => _sega(data),
      GameSystem.sfc =>
        data.length >= 32768 &&
            data.length <= 16 * 1024 * 1024 &&
            (data.length % 1024 == 0 || data.length % 1024 == 512),
      GameSystem.ps1 =>
        data.length >= 2048 &&
            data.length <= 4 * 1024 * 1024 &&
            ascii.decode(data.sublist(0, 8), allowInvalid: true) == 'PS-X EXE',
      _ => false,
    };
    if (!valid) throw FormatException('${system.label} 游戏文件无效或不完整');
    final id = _digest(data);
    final game = games.where((e) => e.digest == id).firstOrNull;
    return Cartridge(
      name,
      game?.title ??
          (system == GameSystem.ps1 ? identifyPs1(name)?.title : null) ??
          path.basenameWithoutExtension(name),
      id,
      data,
      null,
      null,
      system: system,
    );
  }

  Cartridge decode(String name, Uint8List bytes, {String? expected}) {
    if (bytes.length < 16 ||
        ByteData.sublistView(bytes).getUint32(0) != 0x4e45531a) {
      throw const FormatException('未识别到 NES 卡带文件头');
    }
    final offset = bytes[6] & 4 == 0 ? 16 : 528;
    final nes2 = bytes[7] & 12 == 8;
    int size(int low, int high, int unit) {
      if (nes2 && high == 15) {
        final exponent = low >> 2;
        return exponent > 24
            ? maxRom + 1
            : (1 << exponent) * (1 + (low & 3) * 2);
      }
      return (low + (nes2 ? high * 256 : 0)) * unit;
    }

    final program = size(bytes[4], bytes[9] & 15, 16384);
    final end = offset + program + size(bytes[5], bytes[9] >> 4, 8192);
    if (program == 0 || end > bytes.length || bytes.length > maxRom) {
      throw const FormatException('卡带数据不完整或容量不支持');
    }
    String hash(List<int> data) => sha1.convert(data).toString().toUpperCase();
    final digest = hash(bytes);
    if (expected != null && digest != expected) {
      throw const FormatException('内置卡带校验失败');
    }
    final bare = hash(Uint8List.sublistView(bytes, offset, end));
    final game = games.where((item) => item.digest == digest).firstOrNull;
    final exact = digest == demoHash
        ? const Profile(
            'Rainfall · 雨滴',
            [demoHash],
            {'0025:08': '无限生命', '0027:09': '无限闪电'},
          )
        : profiles
              .where(
                (item) =>
                    item.hashes.contains(digest) || item.hashes.contains(bare),
              )
              .firstOrNull;
    return Cartridge(
      name,
      game?.title ?? exact?.title ?? path.basenameWithoutExtension(name),
      digest,
      _mapped(bytes, digest),
      exact,
      game?.suggestion,
    );
  }
}

class Cartridge {
  const Cartridge(
    this.name,
    this.title,
    this.digest,
    this.bytes,
    this.exact,
    this.suggestion, {
    this.system = GameSystem.fc,
    this.sourcePath,
    this.fbneo = false,
    this.companions = const {},
  });
  final GameSystem system;
  final String? sourcePath;
  final bool fbneo;
  final Map<String, Uint8List> companions;
  final String name, title, digest;
  final Uint8List bytes;
  final Profile? exact;
  final String? suggestion;
  bool get demo => digest == demoHash;
}

Uint8List _mapped(Uint8List data, String digest) {
  const bank = 16384;
  switch (digest) {
    case '3D21EE0B0A632A8C7CCBEA6CE5BDE8D880C37223':
      return Uint8List.fromList(data)
        ..[16 + 0x37019] = 0xa9
        ..[17 + 0x37019] = 8;
    case 'F5F295588EF93BB1AC44D16DF184AC67AB678167':
    case 'B1085A5F0C6F45A9E40EBF782455D80D410D173F':
      const end = 16 + 9 * bank;
      final result = BytesBuilder(copy: false)
        ..add(Uint8List.sublistView(data, 0, end));
      for (int index = 0; index < 7; index++) {
        result.add(Uint8List.sublistView(data, end - bank, end));
      }
      result.add(Uint8List.sublistView(data, end));
      return result.takeBytes()..[4] = 16;
    case '94B52FDEDE6D334BAEBA06026492EF50CC37407C':
      final result = BytesBuilder(copy: false)
        ..add(Uint8List.sublistView(data, 0, 16 + 15 * bank))
        ..add(Uint8List.sublistView(data, data.length - bank));
      for (int index = 0; index < 8; index++) {
        result.add(Uint8List.sublistView(data, data.length - 2 * bank));
      }
      return result.takeBytes()..[4] = 32;
    case 'A060B8A59FDDB1B65F6B4E7654954D0DC8AB4195':
      return Uint8List.fromList(data)
        ..[6] = 0x63
        ..[7] = 0xc0;
    case '61C396D07AAE17B391121F07CF9BA92BEC0CA736':
    case 'C2ADD8E26655BA9B6774197DC1A6E730F0A92C0B':
      return Uint8List.fromList(data)
        ..[6] = 0x72
        ..[7] = 0xc0;
    default:
      return data;
  }
}
