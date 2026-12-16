import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'downloads.dart';
import 'download_page.dart';
import 'library.dart';

const _gold = Color(0xffffc560);
const _mint = Color(0xff8ce5c8);

class OnlineCover extends StatelessWidget {
  const OnlineCover(this.game, {required this.ready, super.key});
  final Game game;
  final bool ready;
  @override
  Widget build(BuildContext context) {
    final src = game.source!;
    final color = switch (game.system) {
      GameSystem.gb => const Color(0xff4d733a),
      GameSystem.md => const Color(0xff366bc2),
      GameSystem.ps1 => const Color(0xff8853a8),
      GameSystem.arcade => const Color(0xffbe5036),
      _ => const Color(0xff277c7c),
    };
    final icon = switch (game.genre) {
      '射击' => Icons.rocket_launch_rounded,
      '益智' => Icons.extension_rounded,
      '赛车' => Icons.sports_motorsports_rounded,
      '体育' => Icons.sports_baseball_rounded,
      '策略' => Icons.castle_rounded,
      '格斗' => Icons.sports_mma_rounded,
      '冒险' => Icons.explore_rounded,
      '音乐' => Icons.music_note_rounded,
      _ => Icons.sports_esports_rounded,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, const Color(0xff10192d)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _Stars(int.parse(game.digest.substring(0, 6), radix: 16)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 28),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 36, color: Colors.white70),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: 150,
                    child: Text(
                      src.original.toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 1.3,
                        height: 1.08,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.black45,
              height: 26,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    ready
                        ? Icons.offline_pin_rounded
                        : src.url == null
                        ? Icons.open_in_new_rounded
                        : Icons.download_rounded,
                    size: 15,
                    color: ready ? _mint : _gold,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    ready
                        ? '已下载 · 开玩'
                        : src.url == null
                        ? '原站下载'
                        : '下载开玩',
                    style: TextStyle(
                      color: ready ? _mint : _gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stars extends CustomPainter {
  const _Stars(this.seed);
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: .19);
    var x = seed;
    for (var i = 0; i < 32; i++) {
      x = (1664525 * x + 1013904223) & 0xffffffff;
      final a = (x & 255) / 255 * size.width,
          b = ((x >> 8) & 255) / 255 * size.height;
      canvas.drawRect(
        Rect.fromLTWH(a, b, i % 4 == 0 ? 3 : 1.5, i % 4 == 0 ? 3 : 1.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Stars old) => old.seed != seed;
}

class OnlinePanel extends StatefulWidget {
  const OnlinePanel({
    super.key,
    required this.game,
    required this.library,
    required this.store,
    this.cachedError,
  });
  final Game game;
  final Library library;
  final GameDownloads store;
  final String? cachedError;
  @override
  State<OnlinePanel> createState() => _OnlinePanelState();
}

class _OnlinePanelState extends State<OnlinePanel> {
  Game get game => widget.game;
  GameSource get src => game.source!;
  GameTransfer? transfer;
  double fraction = 0;
  bool importing = false, browsing = false;
  String? error;
  bool get busy => transfer != null || importing;
  @override
  void initState() {
    super.initState();
    error = widget.cachedError;
    if (error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(true);
      });
    }
  }

  @override
  void dispose() {
    transfer?.cancel();
    super.dispose();
  }

  Future<void> _run(bool download) async {
    if (busy) return;
    final site = download && src.url == null;
    final job = download && !site ? GameTransfer() : null;
    setState(() {
      error = null;
      transfer = job;
      importing = job == null;
      browsing = site;
      fraction = 0;
    });
    try {
      final Cartridge result;
      if (site) {
        final received = await widget.store.fromSite(game, widget.library, (
          dir,
        ) async {
          final done = await presentDownloadPage(game, dir);
          if (mounted) setState(() => browsing = false);
          return done;
        });
        if (received == null) return;
        result = received;
      } else if (job != null) {
        result = await widget.store.download(game, widget.library, job, (
          progress,
        ) {
          if (mounted && (progress >= 1 || progress - fraction >= .01)) {
            setState(() => fraction = progress);
          }
        });
      } else {
        final disc = game.file.endsWith('.cue');
        final type = XTypeGroup(
          label: game.system.label,
          extensions: switch (game.system) {
            GameSystem.arcade => ['zip'],
            GameSystem.md => ['md', 'bin', 'gen'],
            GameSystem.gb => ['gb'],
            GameSystem.gba => ['gba', 'bin'],
            _ =>
              disc
                  ? ['zip', 'cue', 'bin', 'chd', 'iso', 'pbp']
                  : ['ps-exe', 'exe', 'psx'],
          },
        );
        final paths = disc
            ? await openFiles(acceptedTypeGroups: [type])
            : [
                ?await openFile(acceptedTypeGroups: [type]),
              ];
        if (!mounted || paths.isEmpty) return;
        result = await widget.store.importFiles(
          game,
          widget.library,
          paths.map((x) => File(x.path)).toList(),
        );
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, result);
      }
    } on FormatException catch (e) {
      error = e.message;
    } on PlatformException catch (e) {
      error = e.message ?? '网页下载未完成，请重试。';
    } on FileSystemException {
      error = '文件读取或保存失败。请检查磁盘空间、文件权限和游戏版本。';
    } on TimeoutException {
      error = '连接超时。请重试，或在原站获取后导入。';
    } on SocketException {
      error = '暂时无法连接原站。已下载的游戏仍可离线游玩。';
    } on Object {
      error = '无法完成操作，请核对文件或稍后重试。';
    } finally {
      if (mounted) {
        setState(() {
          transfer = null;
          importing = false;
          browsing = false;
        });
      }
    }
  }

  Future<void> _website() async {
    try {
      if (await visitSource(src)) return;
    } on Object {
      /* allow copying the address */
    }
    if (mounted) setState(() => error = '无法打开浏览器，请复制下方来源地址。');
  }

  @override
  Widget build(BuildContext context) {
    final online = src.url != null;
    final help = !online
        ? pageHint(game)
        : src.isRelease
        ? '从作者的 GitHub 发布页下载 PS1 光盘包，校验后自动解压、载入，后续可离线玩。'
        : '从 GitHub 原仓库下载并校验，成功后自动启动。以后可以在「已下载」中离线玩。';
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(game.title),
        content: SizedBox(
          width: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                [
                  game.system.label,
                  src.original,
                  if (src.size != null) src.sizeText,
                ].join('  ·  '),
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                [src.author, ?src.license].join('  ·  '),
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Text(help),
              if (online && src.note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    src.note!,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ),
              if (busy) ...[
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: importing || fraction == 0 ? null : fraction,
                ),
                const SizedBox(height: 7),
                Text(
                  importing
                      ? browsing
                            ? '等待你在原站选择下载…'
                            : '正在校验并载入…'
                      : fraction == 1
                      ? src.isRelease
                            ? '正在校验并解压光盘…'
                            : '正在校验文件…'
                      : '正在下载  ${(fraction * 100).floor()}%',
                  style: const TextStyle(color: _mint),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Color(0xffffb19c))),
              ],
              if (!busy)
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: src.page.toString()),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('已复制来源链接')));
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(src.page.host),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: importing
                ? null
                : () {
                    transfer?.cancel();
                    Navigator.pop(context);
                  },
            child: Text(transfer != null ? '取消下载' : '关闭'),
          ),
          if (!busy) ...[
            TextButton(
              onPressed: () => _run(false),
              child: Text(
                game.system == GameSystem.arcade ? '选择 ZIP 开玩' : '选择文件开玩',
              ),
            ),
            TextButton(onPressed: _website, child: const Text('外部浏览器')),
            FilledButton.icon(
              onPressed: () => _run(true),
              icon: Icon(
                online ? Icons.refresh : Icons.open_in_browser_rounded,
              ),
              label: Text(online ? '重新下载' : '原站下载'),
            ),
          ],
        ],
      ),
    );
  }
}
