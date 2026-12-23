import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Bulk arcade additions retain their artwork and matching BIOS files',
    () async {
      final library = await Library.load();
      final additions = library.search('街机大扩充', false);
      const drivers = {
        'baddudes.zip',
        'btime2.zip',
        'kungfum.zip',
        'lwings.zip',
        'savgbees.zip',
        'sectionz.zip',
        '2020bb.zip',
        'alpham2.zip',
        'aof.zip',
        'aof2.zip',
        'aof3.zip',
        'bstars2.zip',
        'burningf.zip',
        'doubledr.zip',
        'fatfursp.zip',
        'fatfury1.zip',
        'fatfury3.zip',
        'garou.zip',
        'gpilots.zip',
        'kof2003.zip',
        'kizuna.zip',
        'kof94.zip',
        'kof95.zip',
        'kof96.zip',
        'lastblad.zip',
        'lastbld2.zip',
        'lresort.zip',
        'magdrop2.zip',
        'magdrop3.zip',
        'maglord.zip',
        'mutnat.zip',
        'nam1975.zip',
        'ninjamas.zip',
        'pbobbl2n.zip',
        'pbobblen.zip',
        'rbff1.zip',
        'rbff2.zip',
        'rbffspec.zip',
        'roboarmy.zip',
        's1945p.zip',
        'samsh5sp.zip',
        'samsho.zip',
        'samsho2.zip',
        'samsho3.zip',
        'samsho4.zip',
        'samsho5.zip',
        'savagere.zip',
        'sengoku.zip',
        'sengoku2.zip',
        'shocktr2.zip',
        'ssideki.zip',
        'ssideki2.zip',
        'ssideki3.zip',
        'ssideki4.zip',
        'svc.zip',
        'tophuntr.zip',
        'twinspri.zip',
        'wh1.zip',
        'wh2.zip',
        'whp.zip',
        'wjammers.zip',
        'cawing.zip',
        'slammast.zip',
        'megaman.zip',
        'msword.zip',
        'nemo.zip',
        'pnickj.zip',
        'sf2ce.zip',
        'varth.zip',
      };
      expect(additions.map((game) => game.driver), unorderedEquals(drivers));
      expect(
        library.games.where((game) => game.system == GameSystem.arcade),
        hasLength(106),
      );
      for (final game in additions) {
        expect(game.fbneo, isTrue, reason: game.title);
        expect(library.search(game.title, false), contains(same(game)));
        expect(library.search(game.driver!, false), contains(same(game)));
        final cartridge = await library.bundled(game);
        final chips = <int>{};
        for (final bytes in [cartridge.bytes, ...cartridge.companions.values]) {
          final archive = ZipDecoder().decodeBytes(bytes, verify: true);
          chips.addAll(
            archive.files
                .where((file) => file.isFile)
                .map((file) => getCrc32(file.content)),
          );
        }
        final driver = game.driver!.replaceFirst('.zip', '');
        final parts = library.classicFiles[game.driver]!.fbneo[driver]!;
        expect(
          chips,
          containsAll(parts.values.expand((part) => part)),
          reason: game.title,
        );
        expect(
          cartridge.companions.keys,
          unorderedEquals(
            game.dependencies.keys.map((name) => name.split('/').last),
          ),
        );
        for (final artwork in [game.cover, game.preview]) {
          expect(
            (await rootBundle.load('$assets$artwork')).lengthInBytes,
            greaterThan(100),
          );
        }
      }
    },
  );

  test(
    'New GitHub arcade games match their cores and restore after offline reloads',
    () async {
      final library = await Library.load();
      final additions = library.search('街机新收录', false);
      const drivers = {
        'wof.zip',
        'captcomm.zip',
        'knights.zip',
        'kod.zip',
        'ffight.zip',
        'sf2.zip',
        '3wonders.zip',
        'strider.zip',
        '1941.zip',
        'unsquad.zip',
        'mtwins.zip',
        'mercs.zip',
      };
      expect(additions.map((game) => game.driver), unorderedEquals(drivers));
      expect(
        library.games.map((game) => game.digest).toSet(),
        hasLength(library.games.length),
      );
      final directory = Directory.systemTemp.createTempSync('star-new-arcade-');
      final machine = Machine(directory)..rewindSeconds = 0;
      addTearDown(() {
        machine.close();
        directory.deleteSync(recursive: true);
      });
      for (final game in additions) {
        expect(game.system, GameSystem.arcade);
        expect(game.fbneo, isTrue, reason: game.title);
        expect(
          library.search(game.title, false),
          contains(same(game)),
          reason: game.title,
        );
        for (final artwork in [game.cover, game.preview]) {
          expect(
            (await rootBundle.load('$assets$artwork')).lengthInBytes,
            greaterThan(100),
          );
        }
        final cartridge = await library.bundled(game);
        final driver = game.driver!.replaceFirst('.zip', '');
        final profile = library.classicFiles[game.driver]!;
        final versions = game.fbneo ? profile.fbneo : profile.mame;
        final archive = ZipDecoder().decodeBytes(cartridge.bytes, verify: true);
        final chips = {
          for (final file in archive.files.where((file) => file.isFile))
            getCrc32(file.content),
        };
        expect(
          chips,
          containsAll(versions[driver]![driver]!),
          reason: game.title,
        );
        final imported = File('${directory.path}/${game.driver}')
          ..writeAsBytesSync(cartridge.bytes);
        final local = await library.local(imported.path);
        expect(local.system, GameSystem.arcade);
        expect(local.digest, cartridge.digest);
        machine.load(local);
        machine.step();
        expect(machine.fps, inInclusiveRange(49, 61));
        machine.close();
        machine.load(cartridge);
        for (int frame = 0; frame < 1200; frame++) {
          machine.step((
            frame >= 900 && frame < 906
                ? 4
                : frame >= 960 && frame < 966
                ? 8
                : 128 | 1,
            0,
          ));
        }
        final saved = machine.capture();
        expect(saved.pixels.toSet().length, greaterThan(8), reason: game.title);
        for (int frame = 0; frame < 60; frame++) {
          machine.step((128 | 256, 0));
        }
        final expected = machine.capture().pixels;
        machine.close();
        machine.load(await library.bundled(game));
        machine.restore(saved);
        for (int frame = 0; frame < 60; frame++) {
          machine.step((128 | 256, 0));
        }
        expect(
          machine.capture().pixels,
          orderedEquals(expected),
          reason: game.title,
        );
        machine.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
