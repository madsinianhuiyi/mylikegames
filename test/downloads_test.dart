import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:star_arcade/desktop.dart';
import 'package:star_arcade/disc_archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/downloads.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late GameDownloads downloads;
  late Library lib;
  setUp(() async {
    root = Directory.systemTemp.createTempSync('star-catalogue-');
    downloads = GameDownloads(root);
    lib = await Library.load();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('Every online entry is distinct, pinned or links to the source', () {
    final all = [...lib.games, ...lib.online];
    expect(all.map((e) => e.digest).toSet(), hasLength(all.length));
    expect(lib.online, hasLength(133));
    expect(lib.online.where((g) => g.source!.url != null), hasLength(110));
    for (final game in lib.online) {
      final src = game.source!;
      expect(game.rank(normalize(src.original)), greaterThanOrEqualTo(0));
      expect(src.page.scheme, 'https');
      if (game.system == GameSystem.arcade) {
        expect(src.page.host, 'www.mamedev.org');
        expect(src.chips, isNotEmpty);
        expect(src.url, isNull);
      } else if (!game.file.endsWith('.cue')) {
        expect(src.gitHash, matches(RegExp('^[0-9a-f]{40}\$')));
        expect(src.size, greaterThan(0));
      }
      if (src.url != null) {
        if (src.isRelease) {
          expect(src.releaseHash, hasLength(64));
          expect(src.url!.host, 'github.com');
        } else {
          expect(src.url!.host, 'raw.githubusercontent.com');
        }
      }
      expect(downloads.installed(game), isFalse);
    }
    expect(root.listSync(), isEmpty);
  });

  test('Reject unknown download hosts and paths outside the game cache', () {
    final info = <String, dynamic>{
      'key': 'bad',
      'page': 'https://github.com/gbadev-org/games',
      'file': 'bad.gba',
      'git': '1' * 40,
      'digest': '0' * 40,
      'size': 1,
      'author': 'Tester',
      'original': 'Example',
      'license': 'MIT',
      'url': 'https://example.org/test/game/${'1' * 40}/bad.gba',
    };
    expect(() => GameSource(info), throwsFormatException);
    info.remove('url');
    info['file'] = '../save.gba';
    expect(() => GameSource(info), throwsFormatException);
  });

  test(
    'Manual import, integrity failures, cancellation and cache removal',
    () async {
      final builtIn = lib.games.firstWhere((g) => g.system == GameSystem.gba);
      final bytes = (await lib.bundled(builtIn)).bytes;
      final game = Game({
        'key': 'sample',
        'page': 'https://github.com/gbadev-org/games',
        'file': 'sample.gba',
        'git': gitBlobHash(bytes),
        'digest': 'A' * 40,
        'size': bytes.length,
        'author': 'Tester',
        'original': 'Sample',
        'title': '测试',
        'system': 'gba',
        'cover': '',
        'preview': '',
      });
      final file = File('${root.path}/local.gba')..writeAsBytesSync(bytes);
      final job = GameTransfer()..cancel();
      await expectLater(
        downloads.download(game, lib, job, (_) {}),
        throwsFormatException,
      );
      expect(downloads.installed(game), isFalse);
      await downloads.importFiles(game, lib, [file]);
      expect(downloads.installed(game), isTrue);
      final corrupted = Uint8List.fromList(bytes);
      corrupted[0] ^= 1;
      final bad = File('${root.path}/other.gba')..writeAsBytesSync(corrupted);
      await expectLater(
        downloads.importFiles(game, lib, [bad]),
        throwsFormatException,
      );
      expect((await downloads.load(game, lib)).bytes, bytes);
      final cache = downloads.folder(game).listSync().single as File;
      cache.writeAsBytesSync(corrupted);
      await expectLater(downloads.load(game, lib), throwsFormatException);
      await downloads.remove(game);
      expect(downloads.installed(game), isFalse);
      expect(file.existsSync(), isTrue);
      await expectLater(downloads.remove(builtIn), throwsFormatException);
    },
  );

  test(
    'Multi-track PS1 cache is self-contained and refuses invalid cues',
    () async {
      final g = lib.online.firstWhere((g) => g.file.endsWith('.cue'));
      final cue = File('${root.path}/demo.cue')
        ..writeAsStringSync('FILE "../track.bin" BINARY');
      await expectLater(
        downloads.importFiles(g, lib, [cue]),
        throwsFormatException,
      );
      expect(downloads.installed(g), isFalse);
      final tracks = [
        for (final n in [1, 2])
          File('${root.path}/track $n.bin')
            ..writeAsBytesSync(List.filled(2352 * 32, n)),
      ];
      cue.writeAsStringSync(
        'FILE "track 1.bin" BINARY\n TRACK 01 MODE2/2352\n INDEX 01 00:00:00\nFILE "track 2.bin" BINARY\n TRACK 02 AUDIO\n INDEX 01 00:00:00',
      );
      final cart = await downloads.importFiles(g, lib, [cue, ...tracks]);
      expect(cart.sourcePath, startsWith(downloads.folder(g).path));
      tracks.first.renameSync('${root.path}/other.bin');
      expect((await downloads.load(g, lib)).digest, g.digest);
      File(
        '${downloads.folder(g).path}/track0.bin',
      ).writeAsStringSync('corrupt');
      await expectLater(downloads.load(g, lib), throwsFormatException);
      await downloads.remove(g);
      expect(cue.existsSync(), isTrue);
    },
  );

  test('Only allow GitHub Release CDN redirects', () {
    expect(
      isReleaseHost(
        Uri.parse('https://release-assets.githubusercontent.com/path?a=1'),
      ),
      isTrue,
    );
    for (final uri in [
      'http://release-assets.githubusercontent.com/file',
      'https://objects.githubusercontent.com.example.org/file',
      'https://user@objects.githubusercontent.com/file',
      'https://example.org/file',
    ]) {
      expect(isReleaseHost(Uri.parse(uri)), isFalse);
    }
  });

  test(
    'Official archive extraction is bounded, checksummed and keeps only disc files',
    () async {
      final files = Archive()
        ..addFile(
          ArchiveFile.string(
            'release/demo.cue',
            'FILE "demo.bin" BINARY\n TRACK 01 MODE2/2352\n INDEX 01 00:00:00',
          ),
        )
        ..addFile(
          ArchiveFile('release/demo.bin', 2352 * 32, Uint8List(2352 * 32)),
        )
        ..addFile(ArchiveFile.string('release/unneeded.txt', 'ignore'));
      final bytes = Uint8List.fromList(ZipEncoder().encode(files));
      final tmp = await root.createTemp('zip-');
      await expectLater(
        unpackDisc(bytes, tmp, checksum: '1' * 64),
        throwsFormatException,
      );
      expect(tmp.listSync(), isEmpty);
      final extracted = await unpackDisc(
        bytes,
        tmp,
        checksum: sha256.convert(bytes).toString(),
      );
      expect(extracted, hasLength(2));
      expect(tmp.listSync(), hasLength(2));
      final g = lib.online.firstWhere((g) => g.source!.key == 'penguins');
      final value = await downloads.fromSite(g, lib, (dir) async {
        await File('${dir.path}/game.zip').writeAsBytes(bytes);
        return true;
      });
      expect(value!.digest, g.digest);
      expect((await downloads.load(g, lib)).digest, g.digest);
      await downloads.remove(g);
      expect(await downloads.fromSite(g, lib, (_) async => false), isNull);
      expect(downloads.folder(g).parent.listSync(), isEmpty);
      files.addFile(ArchiveFile.string('../unsafe.bin', 'outside'));
      await expectLater(
        unpackDisc(Uint8List.fromList(ZipEncoder().encode(files)), tmp),
        throwsFormatException,
      );
      expect(File('${root.path}/unsafe.bin').existsSync(), isFalse);
    },
  );

  testWidgets(
    'Browse online, filter, search, open a source and return offline',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1160, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(StarArcade(storage: root, silent: true));
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).first);
        await tester.pumpAndSettle();
      }

      await tap('在线游戏');
      expect(find.text('133 款'), findsOneWidget);
      await tap('可直下');
      expect(find.text('110 款'), findsOneWidget);
      expect(find.text('下载开玩'), findsWidgets);
      tester.view.physicalSize = const Size(360, 560);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(1160, 720);
      await tester.pumpAndSettle();
      await tap('原站下载');
      expect(find.text('23 款'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Gridlee');
      await tester.pumpAndSettle();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        Desktop.channel,
        (call) async => false,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(Desktop.channel, null),
      );
      await tester.tap(find.byType(GameCard).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 30 && find.text('外部浏览器').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.text('外部浏览器'), findsOneWidget);
      expect(find.text('选择 ZIP 开玩'), findsOneWidget);
      await tap('关闭');
      await tap('已下载');
      expect(find.text('0 款'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
