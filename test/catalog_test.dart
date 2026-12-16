import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('New editions are searchable without duplicating cartridges', () async {
    final catalog = await Library.load();
    final additions = catalog.games.where(
      (g) => g.cover.startsWith('img/nes-'),
    );
    expect(additions, hasLength(134));
    for (final game in additions) {
      expect(game.genre, isNot('其他'), reason: game.title);
      expect(catalog.search(game.title, false).first.digest, game.digest);
    }
    for (final term in ['KOF96', '拳皇96', 'qh96']) {
      expect(catalog.search(term, false).first.title, '拳皇96');
    }
    expect(catalog.search('侍魂2', false), hasLength(1));
    expect(
      catalog.search('三国志英杰传', false).map((g) => g.file),
      unorderedEquals(['roms/三国志英杰传 (简).nes', 'roms/三国志英杰传 (繁).nes']),
    );
    expect(catalog.search('魂斗罗美版', false).single.title, '魂斗罗 (美版)');
  });

  test(
    'Homebrew games are searchable by title, original name and pinyin',
    () async {
      final catalog = await Library.load();
      final games = catalog.games.where((g) => g.cover.startsWith('img/hb-'));
      expect(games, hasLength(43));
      for (final term in ['自制游戏', 'homebrew']) {
        expect(
          catalog.search(term, false).where((g) => g.system == GameSystem.fc),
          unorderedEquals(games),
        );
      }
      expect(catalog.search('本次新增', false), hasLength(17));
      expect(catalog.search('MK1 NES', false), hasLength(9));
      for (final game in games) {
        expect(game.genre, isNot('其他'), reason: game.title);
        expect(game.cover, isNot(game.preview), reason: game.title);
        expect(catalog.search(game.title, false).first, game);
        expect(catalog.search(game.aliases.first, false).first, game);
      }
      for (final term in ['KUBO', '庫博大冒險', 'kubo da maoxian', 'kbdmx']) {
        expect(catalog.search(term, false).first.title, '库博大冒险');
      }
      expect(catalog.search('F-FF', false).first.coop, isTrue);
      expect(catalog.search('Driar', false).first.coop, isFalse);
      for (final term in ['The Mad Wizard', '疯狂巫师', 'fengkuangwushi', 'fkws']) {
        expect(catalog.search(term, false).first.title, '疯狂巫师');
      }
      expect(catalog.search('DABG', false).first.coop, isTrue);
      expect(catalog.search('Codemaster', false).first.coop, isTrue);
      expect(catalog.search('Lala Prologue', false).first.version, '试玩');
      expect(catalog.search('Cadaverion', false).first.title, '古墓推石阵');
      expect(
        catalog.search('雪莉', false).map((g) => g.title),
        containsAll(['女神雪莉', '雪莉的魔靴', '森林雪莉', '作家雪莉', '雪莉历险记']),
      );
    },
  );

  test(
    'All 569 cartridges have artwork, sound, frames and restorable state',
    () async {
      final catalog = await Library.load();
      final fc = catalog.games.where((g) => g.system == GameSystem.fc);
      expect(fc.length, 569);
      expect(catalog.profiles.length, 34);
      final directory = Directory.systemTemp.createTempSync('star-catalog-');
      final machine = Machine(directory);
      addTearDown(() {
        machine.close();
        directory.deleteSync(recursive: true);
      });
      final failures = <String>[];
      for (final game in fc) {
        for (final image in [game.cover, game.preview]) {
          expect(
            (await rootBundle.load('$assets$image')).lengthInBytes,
            greaterThan(0),
          );
        }
        final cartridge = await catalog.bundled(game);
        machine.load(cartridge);
        expect(arcadeWidth(), 256, reason: game.title);
        expect(arcadeHeight(), 240, reason: game.title);
        bool visible = false;
        for (int frame = 2; frame <= 1800; frame++) {
          arcadeStep(frame > 480 && frame % 150 < 5 ? 8 : 0, 0);
          if (frame % 30 != 0 || arcadeSamples() == 0) continue;
          final pixels = arcadePixels().cast<Uint32>().asTypedList(256 * 240);
          int edges = 0;
          for (int pixel = 3; pixel < pixels.length; pixel += 3) {
            if (pixels[pixel] != pixels[pixel - 1] && ++edges > 12) break;
          }
          if (edges > 12) {
            visible = true;
            break;
          }
        }
        if (!visible) failures.add(game.title);
        final before = machine.capture();
        final memory = Uint8List.fromList(arcadeRam().asTypedList(2048));
        Uint8List advance() {
          for (int i = 0; i < 30; i++) {
            arcadeStep(i < 3 ? 8 : 0, 0);
          }
          return Uint8List.fromList(arcadePixels().asTypedList(256 * 240 * 4));
        }

        final expected = advance();
        machine.close();
        machine.load(cartridge);
        machine.restore(before);
        if (!listEquals(memory, arcadeRam().asTypedList(2048)) ||
            !listEquals(expected, advance())) {
          failures.add('${game.title} 读档后状态不同');
        }
      }
      expect(failures, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
