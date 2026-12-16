import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/downloads.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';
import 'package:star_arcade/main.dart';
import 'package:star_arcade/ps1_titles.dart';
import 'package:star_arcade/storage.dart';

// A tiny original LCD test. Change the background palette once per VBlank.
// No external assets or downloaded cartridge bytes are required.
Uint8List _displayTest() {
  final bytes = Uint8List(32768);
  bytes.setAll(0x100, [0xc3, 0x50, 0x01, 0, 0xce, 0xed, 0x66, 0x66]);
  bytes.setAll(0x134, 'LCD TEST'.codeUnits);
  bytes.setAll(0x150, [
    0xf3, 0x0e, 0, // DI, LD C,0
    0xf0, 0x44, 0xfe, 0x90, 0x20, 0xfa, // wait for line 144
    0x0c, 0x79, 0xe0, 0x47, // BGP = ++C
    0xf0, 0x44, 0xfe, 0x90, 0x28, 0xfa, // leave line 144
    0x18, 0xee,
  ]);
  for (int i = 0x134; i <= 0x14c; i++) {
    bytes[0x14d] = (bytes[0x14d] - bytes[i] - 1) & 255;
  }
  return bytes;
}

class _MemoryTransfer extends GameTransfer {
  _MemoryTransfer(this.bytes);
  final Uint8List bytes;
  @override
  Future<Uint8List> fetch(
    GameSource source,
    void Function(double) progress,
  ) async {
    progress(1);
    return bytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Library lib;
  setUp(() async {
    root = Directory.systemTemp.createTempSync('star-gb-');
    lib = await Library.load();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('Paddle Demo is pinned to a specific public Game Boy file', () {
    final g = lib.online.singleWhere((g) => g.system == GameSystem.gb);
    expect(
      g.source!.url.toString(),
      'https://raw.githubusercontent.com/lihangyun/retro-emu/8d4ceea21ac7a6c58d2e676e63593d51b4d2fd41/roms/paddle-demo.gb',
    );
    expect(g.source!.size, 32768);
    expect(g.source!.gitHash, 'ed015f2b26e33f1c6718223e4d7455b601f89eff');
    expect(g.rank(normalize('弹球')), greaterThanOrEqualTo(0));
    expect(g.rank(normalize('Paddle Demo')), greaterThanOrEqualTo(0));
    expect(lib.games.where((g) => g.system == GameSystem.gb), isEmpty);
    expect(
      () => lib.checkedFile('wrong.gb', Uint8List(32768)),
      throwsFormatException,
    );
    expect(
      () => lib.checkedFile('short.gb', Uint8List(60)),
      throwsFormatException,
    );
  });

  test(
    'GB download path, blob validation, mGBA video, saves, offline cache and ZIP import',
    () async {
      final bytes = _displayTest();
      final sample = Game({
        'key': 'lcd',
        'title': 'LCD',
        'system': 'gb',
        'file': 'lcd.gb',
        'original': 'LCD',
        'author': 'Test',
        'page': 'https://github.com/test/fixture',
        'digest': 'D' * 40,
        'git': gitBlobHash(bytes),
        'size': bytes.length,
        'cover': '',
        'preview': '',
      });
      final downloads = GameDownloads(root);
      final machine = Machine(root)..rewindSeconds = 0;
      addTearDown(machine.close);
      final cart = await downloads.download(
        sample,
        lib,
        _MemoryTransfer(bytes),
        (_) {},
      );
      expect(cart.sourcePath, isNull);
      machine.load(cart);
      final colors = <int>{};
      for (int i = 0; i < 120; i++) {
        machine.step((0, 0));
        if (i > 50) colors.add(machine.capture().pixels.first);
      }
      expect((machine.width, machine.height), (160, 144));
      expect(colors.length, greaterThan(1));
      machine.saveSlot('1');
      machine.close();
      final bad = Uint8List.fromList(bytes)..[0x400] = 9;
      await expectLater(
        downloads.download(sample, lib, _MemoryTransfer(bad), (_) {}),
        throwsFormatException,
      );
      machine.load(await GameDownloads(root).load(sample, lib));
      machine.loadSlot('1');
      expect(machine.frames, 120);
      machine.close();
      final zip = Archive()..add(ArchiveFile('demo.GB', bytes.length, bytes));
      final input = File('${root.path}/example.zip')
        ..writeAsBytesSync(ZipEncoder().encode(zip));
      expect((await lib.local(input.path)).system, GameSystem.gb);
      await downloads.remove(sample);
      expect(downloads.installed(sample), isFalse);
      expect(Snapshot.slot(root, sample.digest, '1').existsSync(), isTrue);
    },
  );

  test(
    'PS1 title matching keeps disc numbers and avoids substring guesses',
    () {
      expect(identifyPs1('Crash Bandicoot (USA) [Rev 1].chd')?.title, '古惑狼');
      expect(
        identifyPs1(
          'Crash Bandicoot 2 - Cortex Strikes Back (Europe).cue',
        )?.title,
        '古惑狼2',
      );
      expect(
        identifyPs1('Resident Evil 2 (USA) (Disc 2).chd')?.title,
        '生化危机2 · 第 2 碟',
      );
      expect(identifyPs1('铁拳.pbp')?.names, contains('Tekken'));
      expect(identifyPs1('Unknown Driver v2.iso'), isNull);
    },
  );

  testWidgets(
    'Local PS1 titles are searchable in both languages and not offered as downloads',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1160, 720);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final prefs = Preferences(root);
      final id = 'E' * 40;
      prefs.local[id] = '${root.path}/Silent Hill (USA).chd';
      prefs.systems[id] = 'ps1';
      prefs.save();
      await t.pumpWidget(StarArcade(storage: root, silent: true));
      await t.pumpAndSettle();
      for (final query in ['Silent Hill', '寂静岭']) {
        await t.enterText(find.byType(TextField), query);
        await t.pumpAndSettle();
        expect(find.byKey(ValueKey(id)), findsOneWidget);
        expect(find.text('寂静岭'), findsWidgets);
      }
      await t.tap(find.text('在线游戏').first);
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey(id)), findsNothing);
      await t.enterText(find.byType(TextField), 'Paddle Demo');
      await t.pumpAndSettle();
      expect(find.text('弹球试玩'), findsOneWidget);
      expect(find.text('下载开玩'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
