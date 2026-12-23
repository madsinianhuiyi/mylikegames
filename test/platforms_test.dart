import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';
import 'package:star_arcade/main.dart';
import 'package:star_arcade/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Library lib;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('star-cores-');
    lib = await Library.load();
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test(
    'Bundled arcade games retain their driver names and BIOS across offline reloads',
    () async {
      final games = lib.search('本次街机新增', false);
      expect(games, hasLength(24));
      expect(games.where((game) => game.fbneo), hasLength(23));
      expect(games.any((game) => game.driver == 'kovshxas.zip'), isFalse);
      final machine = Machine(dir)..rewindSeconds = 0;
      addTearDown(machine.close);
      for (final driver in ['mslug.zip', 'kovshp.zip', 'sfiii3.zip']) {
        final game = games.singleWhere((game) => game.driver == driver);
        final cartridge = await lib.bundled(game);
        machine.load(cartridge);
        final content = Directory('${dir.path}/content/${game.digest}');
        expect(File('${content.path}/$driver').existsSync(), isTrue);
        for (final dependency in game.dependencies.entries) {
          final filename = dependency.key.split('/').last;
          final bytes = File('${content.path}/$filename').readAsBytesSync();
          expect(
            sha1.convert(bytes).toString().toUpperCase(),
            dependency.value,
          );
        }
        for (int frame = 0; frame < 600; frame++) {
          machine.step((
            frame < 6
                ? 4
                : frame < 12
                ? 8
                : 128,
            0,
          ));
        }
        final saved = machine.capture();
        for (int frame = 0; frame < 60; frame++) {
          machine.step((128 | 256, 0));
        }
        final expected = machine.capture().pixels;
        machine.close();
        machine.load(await lib.bundled(game));
        machine.restore(saved);
        for (int frame = 0; frame < 60; frame++) {
          machine.step((128 | 256, 0));
        }
        expect(
          machine.capture().pixels,
          orderedEquals(expected),
          reason: driver,
        );
        machine.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'All bundled platforms boot, draw pixels and restore after switching cores',
    () async {
      final m = Machine(dir)..rewindSeconds = 0;
      addTearDown(m.close);
      final games = lib.games.where((g) => g.system != GameSystem.fc);
      expect(
        games.map((g) => g.system).toSet(),
        GameSystem.values.skip(1).where((s) => s != GameSystem.gb).toSet(),
      );
      expect(games, hasLength(116));
      for (final g in games) {
        debugPrint('Loading ${g.system.label} ${g.title}');
        for (final image in [g.cover, g.preview]) {
          expect(
            (await rootBundle.load('$assets$image')).lengthInBytes,
            greaterThan(100),
          );
        }
        final cart = await lib.bundled(g);
        m.load(cart);
        expect(m.fps, inInclusiveRange(49, 61));
        final frames = <int>{};
        for (int i = 0; i < 550; i++) {
          final input = i == 20 || i == 21
              ? 4
              : i >= 370 && i < 380
              ? 8
              : i >= 410 && i < 422
              ? 1
              : i >= 470 && i < 490
              ? 128
              : 0;
          m.step((input, 0));
          if (i % 15 == 0) {
            final values = arcadePixels().cast<Uint32>().asTypedList(
              m.width * m.height,
            );
            frames.add(
              Object.hashAll([
                for (int j = 0; j < values.length; j += 17) values[j],
              ]),
            );
          }
        }
        expect(frames.length, greaterThan(1), reason: g.title);
        expect(m.canSnapshot, isTrue);
        m.saveSlot('1');
        final snap = Snapshot.read(m.slot('1'), g.digest);
        expect(snap.width, m.width);
        expect(snap.height, m.height);
        expect(snap.thumbnail.length, greaterThan(80));
        m.close();
        m.load(cart);
        m.loadSlot('1');
        expect(m.frames, 550);
        m.step();
        m.close();
        m.load(await lib.bundled());
        expect(arcadeWidth(), 256);
        m.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
  test('Local formats and extended input', () async {
    for (final game in lib.games.where((g) => g.system != GameSystem.fc)) {
      final cart = await lib.bundled(game);
      final f = File('${dir.path}/${cart.name}')..writeAsBytesSync(cart.bytes);
      if (game.driver == 'kov2nl.zip') {
        await expectLater(lib.local(f.path), throwsFormatException);
        continue;
      }
      final read = await lib.local(f.path);
      expect(read.system, cart.system);
      expect(read.digest, cart.digest);
    }
    final invalid = File('${dir.path}/bad.exe')
      ..writeAsBytesSync([77, 90, ...List.filled(4096, 0)]);
    await expectLater(lib.local(invalid.path), throwsFormatException);
    final cue = File('${dir.path}/bad.cue')
      ..writeAsStringSync('FILE "../other.bin" BINARY');
    await expectLater(lib.local(cue.path), throwsFormatException);
    final controller = Controller();
    controller.press(PhysicalKeyboardKey.keyH);
    controller.press(PhysicalKeyboardKey.keyY);
    controller.press(PhysicalKeyboardKey.keyQ);
    controller.press(PhysicalKeyboardKey.keyE);
    controller.press(PhysicalKeyboardKey.semicolon);
    expect(controller.sample(), (2 + 512 + 1024 + 2048, 512));
  });
  testWidgets('Platform tabs keep console selection when searching', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 760);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(StarArcade(storage: dir, silent: true));
    await t.pumpAndSettle();
    for (final s in GameSystem.values.skip(1)) {
      final tab = find.byKey(ValueKey('system-${s.name}'));
      await t.ensureVisible(tab);
      await t.tap(tab);
      await t.pumpAndSettle();
      final items = [...lib.games, ...lib.online].where((g) => g.system == s);
      expect(find.text('${items.length} 款'), findsOneWidget);
      expect(find.text(items.first.title), findsOneWidget);
    }
    await t.enterText(find.byType(TextField), 'Tetrade');
    await t.pumpAndSettle();
    expect(find.text('方块擂台'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
