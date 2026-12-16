import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;

import 'arcade.dart';
import 'desktop.dart';
import 'disc_archive.dart';
import 'library.dart';

/// All URLs come from the bundled catalogue. Only an explicit user action
/// opens the browser or starts a download.
Future<bool> visitSource(GameSource source) =>
    _openAddress(source.page.toString());

enum SteamAction { store, install, run }

String? steamAddress(ArcadeTitle game, SteamAction action, String platform) {
  final appId = game.steam;
  if (appId == null) return null;
  if (action == SteamAction.store) {
    return 'https://store.steampowered.com/app/${game.storePage}/?l=schinese';
  }
  if (!game.steamSupports(platform)) return null;
  return 'steam://${action.name}/$appId';
}

Future<bool> openSteamEdition(ArcadeTitle game, SteamAction action) async {
  final address = steamAddress(game, action, Platform.operatingSystem);
  if (address == null) return false;
  if (Platform.isMacOS && action != SteamAction.store) {
    return await Desktop.channel.invokeMethod<bool>('steamGame', {
          'action': action.name,
          'app': game.steam,
        }) ??
        false;
  }
  return _openAddress(address);
}

Future<bool> _openAddress(String address) async {
  if (Platform.isMacOS) {
    return await Desktop.channel.invokeMethod<bool>('openSource', address) ??
        false;
  }
  if (!Platform.isWindows) return false;
  final shell = DynamicLibrary.open('shell32.dll')
      .lookupFunction<
        IntPtr Function(
          IntPtr,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Int32,
        ),
        int Function(
          int,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
        )
      >('ShellExecuteW');
  return using(
    (arena) =>
        shell(
          0,
          'open'.toNativeUtf16(allocator: arena),
          address.toNativeUtf16(allocator: arena),
          nullptr,
          nullptr,
          1,
        ) >
        32,
  );
}

class GameTransfer {
  HttpClient? _client;
  bool _cancelled = false;
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  void check() {
    if (_cancelled) throw const FormatException('下载已取消');
  }

  Future<Uint8List> fetch(
    GameSource source,
    void Function(double) progress,
  ) async {
    check();
    final uri = source.url;
    if (uri == null) throw const FormatException('请从游戏的原网站获取文件');
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..autoUncompress = false;
    try {
      var target = uri;
      late HttpClientResponse response;
      for (var hop = 0; ; hop++) {
        check();
        final request = await client
            .getUrl(target)
            .timeout(const Duration(seconds: 18));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        response = await request.close().timeout(const Duration(seconds: 25));
        if (!response.isRedirect) break;
        final destination = response.headers.value(HttpHeaders.locationHeader);
        if (!source.isRelease ||
            hop >= 2 ||
            destination == null ||
            !isReleaseHost(target.resolve(destination))) {
          throw const FormatException('原站跳转地址不符合目录要求。');
        }
        target = target.resolve(destination);
        await response.drain<void>().timeout(const Duration(seconds: 12));
      }
      if (response.statusCode != 200) {
        throw FormatException('原站返回 HTTP ${response.statusCode}，可以重试或从原站手动获取。');
      }
      final length = source.size!;
      if (response.contentLength >= 0 && response.contentLength != length) {
        throw const FormatException('文件大小与目录不符，已停止下载。');
      }
      final data = Uint8List(length);
      var received = 0;
      await for (final part in response.timeout(const Duration(seconds: 18))) {
        check();
        if (received + part.length > length) {
          throw const FormatException('文件超出预期大小');
        }
        data.setRange(received, received + part.length, part);
        received += part.length;
        progress(received / length);
      }
      check();
      if (received != length) throw const FormatException('下载中断，请重试。');
      return data;
    } finally {
      client.close(force: true);
      _client = null;
    }
  }
}

bool isReleaseHost(Uri uri) =>
    uri.scheme == 'https' &&
    !uri.hasPort &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment &&
    const {
      'release-assets.githubusercontent.com',
      'objects.githubusercontent.com',
      'github-releases.githubusercontent.com',
    }.contains(uri.host);

String gitBlobHash(Uint8List bytes) {
  // Git blob IDs cover the type, length, a zero byte and the exact content.
  final data = BytesBuilder(copy: false)
    ..add(ascii.encode('blob ${bytes.length}\x00'))
    ..add(bytes);
  return sha1.convert(data.takeBytes()).toString();
}

class GameDownloads {
  GameDownloads(this.root);
  final Directory root;
  Directory folder(Game game) =>
      Directory(path.join(root.path, 'downloads', game.digest));
  File _target(Game g) => File(
    path.join(folder(g).path, g.file.endsWith('.psx') ? 'game.exe' : g.file),
  );
  File _receipt(Game g) => File(path.join(folder(g).path, 'disc.json'));
  bool installed(Game game) {
    if (game.source == null) return false;
    if (game.file.endsWith('.cue')) return _receipt(game).existsSync();
    return _target(game).existsSync();
  }

  static void _checkArcade(Game g, Uint8List data) {
    final chips = g.source!.chips.toSet();
    if (chips.isEmpty) throw const FormatException('街机目录缺少校验信息');
    final entries = ZipDecoder().decodeBytes(data, verify: true).files;
    if (entries.isEmpty || entries.length > 256) {
      throw const FormatException('不是有效的街机包');
    }
    var total = 0;
    for (final file in entries) {
      if (!file.isFile) continue;
      total += file.size;
      if (file.isSymbolicLink ||
          file.size > 4 * 1024 * 1024 ||
          total > 16 * 1024 * 1024 ||
          file.name.contains(RegExp(r'[/\\:]'))) {
        throw const FormatException('街机包结构不符合要求，请使用官方原版 ZIP');
      }
      chips.remove(sha1.convert(file.content).toString());
    }
    if (chips.isNotEmpty) {
      throw const FormatException('当前 ZIP 版本与 MAME 2003-Plus 有差异，请核对原站的游戏版本。');
    }
  }

  Cartridge _decode(Game game, Library lib, Uint8List data) {
    final src = game.source!;
    if (game.system == GameSystem.arcade) {
      _checkArcade(game, data);
    } else {
      if (data.length != src.size || gitBlobHash(data) != src.gitHash) {
        throw const FormatException('原版文件校验不通过，请检查游戏标题、版本或网络后重试。');
      }
      if (lib.checkedFile(game.file, data).system != game.system) {
        throw const FormatException('请选择对应平台的游戏文件');
      }
    }
    final disk = !game.system.handheld;
    return Cartridge(
      game.file,
      game.title,
      game.digest,
      data,
      null,
      null,
      system: game.system,
      sourcePath: disk ? _target(game).absolute.path : null,
    );
  }

  Future<Cartridge> _save(
    Game game,
    Library lib,
    Uint8List data, {
    GameTransfer? transfer,
  }) async {
    final cart = _decode(game, lib, data);
    final file = _target(game);
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await temp.writeAsBytes(data, flush: true);
      transfer?.check();
      await temp.rename(file.path);
      return cart;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<Cartridge> download(
    Game g,
    Library lib,
    GameTransfer transfer,
    void Function(double) progress,
  ) async {
    final data = await transfer.fetch(g.source!, progress);
    transfer.check();
    if (g.source!.isRelease) {
      return _archive(g, lib, data, transfer);
    }
    return _save(g, lib, data, transfer: transfer);
  }

  Future<Cartridge> _archive(
    Game g,
    Library lib,
    Uint8List data,
    GameTransfer? transfer,
  ) async {
    final base = folder(g).parent;
    await base.create(recursive: true);
    final temp = await base.createTemp('unpack-');
    try {
      final files = await unpackDisc(
        data,
        temp,
        checksum: g.source!.releaseHash,
      );
      transfer?.check();
      return await importFiles(g, lib, files, transfer: transfer);
    } finally {
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  }

  // The site itself presents any required consent and version choices.
  // Its browser has a private destination, never the user's Downloads folder.
  Future<Cartridge?> fromSite(
    Game game,
    Library lib,
    Future<bool> Function(Directory) present,
  ) async {
    if (game.source?.url != null ||
        (game.system != GameSystem.arcade && !game.file.endsWith('.cue'))) {
      throw const FormatException('来源不支持网页下载。');
    }
    final base = folder(game).parent;
    await base.create(recursive: true);
    final temp = await base.createTemp('site-');
    try {
      if (!await present(temp)) return null;
      final files = await temp
          .list(followLinks: false)
          .where((e) => e is File)
          .cast<File>()
          .toList();
      if (files.isEmpty || files.length > 2) {
        throw const FormatException('未收到完整的游戏文件。');
      }
      return await importFiles(game, lib, files);
    } finally {
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  }

  Future<Cartridge> load(Game game, Library lib) async {
    if (game.file.endsWith('.cue')) {
      final record = jsonDecode(await _receipt(game).readAsString()) as Json;
      final file = record['file'] as String;
      if (!RegExp(r'^disc\.(cue|iso|bin|chd|pbp)$').hasMatch(file)) {
        throw const FormatException('镜像记录损坏，请重新导入');
      }
      final disc = await lib.local(path.join(folder(game).path, file));
      if (disc.digest != record['hash']) {
        throw const FormatException('镜像已变更，请重新导入');
      }
      return _disc(game, disc);
    }
    final file = _target(game);
    final size = await file.length();
    if (size > (game.source?.size ?? 16 * 1024 * 1024)) {
      throw const FormatException('缓存异常，请重新获取');
    }
    return _decode(game, lib, await file.readAsBytes());
  }

  Cartridge _disc(Game g, Cartridge c) {
    if (c.system != GameSystem.ps1 || c.sourcePath == null) {
      throw const FormatException('请选择 PS1 光盘镜像');
    }
    return Cartridge(
      c.name,
      g.title,
      g.digest,
      c.bytes,
      null,
      null,
      system: g.system,
      sourcePath: c.sourcePath,
    );
  }

  Future<Cartridge> importFiles(
    Game g,
    Library lib,
    List<File> files, {
    GameTransfer? transfer,
  }) async {
    if (files.isEmpty) throw const FormatException('没有选择文件');
    if (!g.file.endsWith('.cue')) {
      if (files.length != 1 ||
          await files.single.length() > (g.source!.size ?? 16 * 1024 * 1024)) {
        throw const FormatException('请只选择对应的原版文件。');
      }
      return _save(g, lib, await files.single.readAsBytes());
    }
    if (files.length == 1 &&
        path.extension(files.single.path).toLowerCase() == '.zip') {
      final length = await files.single.length();
      if (length <= 0 ||
          length > 256 * 1024 * 1024 ||
          (g.source!.isRelease && length != g.source!.size)) {
        throw const FormatException('光盘包大小异常，请核对下载版本。');
      }
      return _archive(g, lib, await files.single.readAsBytes(), transfer);
    }
    final cues = files.where(
      (f) => path.extension(f.path).toLowerCase() == '.cue',
    );
    if (cues.length > 1 || (cues.isEmpty && files.length != 1)) {
      throw const FormatException('请只选一张光盘及对应的 BIN 音轨');
    }
    final file = cues.isEmpty ? files.single : cues.single;
    final ext = path.extension(file.path).toLowerCase();
    if (!['.cue', '.bin', '.iso', '.chd', '.pbp'].contains(ext)) {
      throw const FormatException(
        '请先解压游戏，选择 CUE 和全部 BIN 文件，或单个 CHD / ISO / PBP 文件。',
      );
    }
    final parent = folder(g);
    await parent.parent.create(recursive: true);
    final tmp = await parent.parent.createTemp('disc-');
    try {
      final entry = File(path.join(tmp.path, 'disc$ext'));
      if (ext == '.cue') {
        if (await file.length() > 131072) {
          throw const FormatException('CUE 文件异常');
        }
        final lines = await file.readAsLines();
        final tracks = <String, String>{};
        var total = 0;
        for (int i = 0; i < lines.length; i++) {
          if (!RegExp(r'^\s*FILE\b', caseSensitive: false).hasMatch(lines[i])) {
            continue;
          }
          final match = RegExp(
            r'^\s*FILE\s+(?:"([^"]+)"|(\S+))\s+BINARY\s*$',
            caseSensitive: false,
          ).firstMatch(lines[i]);
          final name = match?[1] ?? match?[2] ?? '';
          if (name.contains(RegExp(r'[/\\:]')) ||
              !name.toLowerCase().endsWith('.bin') ||
              tracks.length >= 99) {
            throw const FormatException('不支持的 CUE 路径，请选择同目录下的 BIN 音轨');
          }
          if (!tracks.containsKey(name)) {
            // The official Nortis ZIP renamed its only track to nortis.bin
            // but the matching cue still references the SDK template.
            final names = {name.toLowerCase()};
            if (g.source!.key == 'nortis' &&
                names.contains('template.bin') &&
                files.length == 2) {
              names.add('nortis.bin');
            }
            final src = files
                .where(
                  (candidate) =>
                      path.equals(
                        candidate.parent.absolute.path,
                        file.parent.absolute.path,
                      ) &&
                      names.contains(
                        path.basename(candidate.path).toLowerCase(),
                      ),
                )
                .firstOrNull;
            if (src == null ||
                !await src.exists() ||
                await FileSystemEntity.isLink(src.path)) {
              throw const FormatException('找不到音轨，请把 CUE 和所有 BIN 一起选中。');
            }
            final size = await src.length();
            total += size;
            if (size < 1 || total > 1024 * 1024 * 1024) {
              throw const FormatException('光盘内容异常');
            }
            final safe = 'track${tracks.length}.bin';
            await src.copy(path.join(tmp.path, safe));
            tracks[name] = safe;
          }
          lines[i] = 'FILE "${tracks[name]}" BINARY';
        }
        await entry.writeAsString('${lines.join('\n')}\n');
      } else {
        if (await file.length() > 1024 * 1024 * 1024) {
          throw const FormatException('镜像超过 1 GB');
        }
        await file.copy(entry.path);
      }
      final disc = await lib.local(entry.path);
      _disc(g, disc);
      final receipt = {'file': path.basename(entry.path), 'hash': disc.digest};
      await File(
        path.join(tmp.path, 'disc.json'),
      ).writeAsString(jsonEncode(receipt), flush: true);
      // A failed re-import must not replace an existing playable disc.
      if (await parent.exists()) {
        throw const FormatException('当前光盘已导入，请先在已下载中移除旧缓存。');
      }
      transfer?.check();
      await tmp.rename(parent.path);
      return _disc(
        g,
        Cartridge(
          disc.name,
          disc.title,
          disc.digest,
          disc.bytes,
          null,
          null,
          system: g.system,
          sourcePath: path.join(parent.path, path.basename(entry.path)),
        ),
      );
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  }

  Future<void> remove(Game game) async {
    if (game.source == null ||
        !RegExp(r'^[A-F0-9]{40}$').hasMatch(game.digest)) {
      throw const FormatException('无效的缓存地址');
    }
    final dir = folder(game);
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
