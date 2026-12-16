import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/downloads.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';
import 'package:star_arcade/storage.dart';

// This opt-in integration test needs a real connection instead of the
// widget-test HTTP 400 stub.
class _LiveBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _LiveBinding();
  for (final key in [
    'xniq',
    'miniplanets',
    'afska_beat-beast',
    'origamiscienceguy_galactic-quest',
    'solar-guard',
    'gbatris',
    'butano-fighter',
    'nortis',
    'ungame',
    'goodboyadvance',
    'projectmd',
  ]) {
    test(
      'Download and run $key, then relaunch offline',
      () async {
        final dir = Directory.systemTemp.createTempSync('star-live-');
        final machine = Machine(dir)..rewindSeconds = 0;
        addTearDown(() {
          machine.close();
          dir.deleteSync(recursive: true);
        });
        final lib = await Library.load();
        final downloads = GameDownloads(dir);

        final game = lib.online.singleWhere((g) => g.source!.key == key);
        double progress = 0;
        final cart = await downloads.download(
          game,
          lib,
          GameTransfer(),
          (value) => progress = value,
        );
        expect(progress, 1);
        machine.load(cart);
        for (int i = 0; i < 480; i++) {
          machine.step((i % 114 < 3 ? 8 : 0, 0));
        }
        final frame = machine.capture();
        expect(frame.pixels.toSet().length, greaterThan(2), reason: game.title);
        machine.saveSlot('1');
        machine.close();
        final fromDisk = await GameDownloads(dir).load(game, lib);
        machine.load(fromDisk);
        machine.loadSlot('1');
        expect(machine.frames, 480);
        machine.step();
        expect(machine.frames, 481);
        machine.close();
        await downloads.remove(game);
        expect(downloads.installed(game), isFalse);
        expect(Snapshot.slot(dir, game.digest, '1').existsSync(), isTrue);
      },
      skip: (key == 'goodboyadvance' || key == 'projectmd')
          ? !const bool.fromEnvironment('CHECK_REPOSITORY_GAMES')
          : (key == 'nortis' || key == 'ungame')
          ? !const bool.fromEnvironment('CHECK_PS_RELEASES')
          : !const bool.fromEnvironment('CHECK_PUBLIC_DOWNLOADS'),
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
