import 'dart:io';

import 'package:path/path.dart' as path;

import 'desktop.dart';
import 'library.dart';

String pageHint(Game game) {
  if (game.system == GameSystem.arcade) {
    return '勾选仅限非商业使用，再点 Download 下载 ${game.file}。完成后自动校验并启动。';
  }
  return '${game.source!.note ?? '请选择 PS1 版本。'} 下载完成后自动载入。';
}

/// Presents the unmodified, interactive source page. The only files returned
/// are ones downloaded in this window into this request's staging directory.
Future<bool> presentDownloadPage(Game game, Directory destination) async {
  final source = game.source!;
  final url = source.page;
  final arcade = game.system == GameSystem.arcade;
  if (source.url != null ||
      (arcade
          ? url.host != 'www.mamedev.org'
          : !url.host.endsWith('.itch.io'))) {
    throw const FormatException('游戏来源不支持内置下载页。');
  }
  final mode = arcade
      ? 'arcade'
      : source.key == 'stacktower'
      ? 'pair'
      : 'disc';
  final folder = destination.absolute.path;
  if (Platform.isMacOS) {
    return await Desktop.channel.invokeMethod<bool>('downloadPage', {
          'url': url.toString(),
          'folder': folder,
          'mode': mode,
          'hint': pageHint(game),
        }) ??
        false;
  }
  if (Platform.isWindows) {
    final helper = path.join(
      path.dirname(Platform.resolvedExecutable),
      'webview',
      'StarSource.exe',
    );
    if (await File(helper).exists()) {
      final process = await Process.run(helper, [
        url.toString(),
        folder,
        mode,
        pageHint(game),
      ]);
      if (process.exitCode == 0) return true;
      if (process.exitCode == 1) return false;
      if (process.exitCode == 3) {
        throw const FormatException('网页下载失败，请重试或用默认浏览器获取。');
      }
    }
    throw const FormatException(
      '无法启动内置浏览器，请检查 Microsoft Edge WebView2 运行时，或用默认浏览器获取。',
    );
  }
  throw const FormatException('当前系统不支持内置下载页。');
}
