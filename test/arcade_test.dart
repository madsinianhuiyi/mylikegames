import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/arcade.dart';
import 'package:star_arcade/arcade_panel.dart';
import 'package:star_arcade/arcade_batch.dart';
import 'package:star_arcade/desktop.dart';
import 'package:star_arcade/downloads.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';
import 'package:star_arcade/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ArcadeCache cache;
  late Library lib;
  setUp(() async {
    root = Directory.systemTemp.createTempSync('star-classics-');
    cache = ArcadeCache(root);
    lib = await Library.load();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test(
    'Classic names, driver variants and store editions stay separate from installed games',
    () {
      expect(lib.classics, hasLength(485));
      expect(lib.classicFiles, hasLength(1519));
      expect(lib.classics.where((g) => g.steam != null), hasLength(205));
      expect(lib.classics.map((g) => g.maker).toSet(), hasLength(18));
      expect(
        lib.classics.map((g) => g.id).toSet(),
        hasLength(lib.classics.length),
      );
      expect(
        lib.classics.map((g) => g.title).toSet(),
        hasLength(lib.classics.length),
      );
      final capcom = lib.classics.where((g) => g.maker == '卡普空');
      expect(capcom, hasLength(138));
      expect(capcom.where((g) => g.canImport), hasLength(130));
      expect(capcom.expand((g) => g.sets.keys), hasLength(551));
      expect(lib.classics.where((g) => g.free).map((g) => g.id), [
        '1943',
        'sonson',
      ]);
      expect(
        lib.classics.where((g) => g.needsDlc).map((g) => g.dlc).toSet(),
        hasLength(41),
      );
      expect(lib.classicFiles['gng.zip']!.needsDlc, isTrue);
      expect(lib.classicFiles['gng.zip']!.storePage, 1556690);
      expect(lib.classicFiles['gng.zip']!.steam, 1515950);
      expect(lib.classicFiles['megaman.zip']!.storePage, 1842973);
      expect(lib.classicFiles['megaman.zip']!.needsDlc, isTrue);
      expect(lib.classicFiles['sfiii3.zip']!.steam, 586200);
      expect(
        lib.classicFiles['sfex2.zip']!.sets['sfex2']!.keys,
        contains('coh3002c'),
      );
      expect(
        lib.classics.where((g) => !g.canImport).every((g) => g.steam != null),
        isTrue,
      );
      expect(lib.classics.where((g) => g.canImport), hasLength(476));
      expect(lib.games, hasLength(685));
      expect(lib.online, hasLength(133));
      List<String> ids(String query) =>
          lib.classics.where((g) => g.matches(query)).map((g) => g.id).toList();
      expect(ids('合金弹头'), [
        'mslug',
        'mslug2',
        'mslugx',
        'mslug3',
        'mslug4',
        'mslug5',
      ]);
      expect(ids('三国志').take(2), ['wof', 'dw']);
      expect(
        ids('三国战记'),
        containsAll(['kov', 'kovplus', 'kovsh', 'kov2', 'kov2p']),
      );
      expect(ids('西游记'), ['orlegend', 'olds103t']);
      expect(ids('WOFJ.ZIP'), ['wof']);
      expect(ids('sf2.zip'), ['sf2']);
      expect(ids('Capcom 格斗'), containsAll(['sfiii3', 'sfex2', 'vsav']));
      expect(ids('Capcom 街霸3'), contains('sfiii3'));
      expect(
        ids('SNK 拳皇'),
        containsAll(['kof94', 'kof97', 'kof2001', 'kof2002', 'kof2003']),
      );
      expect(ids('Konami 魂斗罗'), containsAll(['contra', 'scontra']));
      expect(ids('世嘉 战斧'), containsAll(['ga2', 'goldnaxe']));
      expect(ids('Namco 铁拳'), contains('tekken3'));
      expect(ids('太东 泡泡龙'), contains('pbobble'));
      expect(ids('双截龙'), containsAll(['ddragon', 'ddragon2', 'ddragon3']));
      expect(ids('Power Stone 2'), ['store-pstone2']);
      expect(ids('吞食天地2'), ['wof']);
      expect(lib.classicFiles['wof.zip']!.sets['wof']!.keys, ['wof']);
      expect(
        lib.classicFiles['mslug.zip']!.sets['mslug']!.keys,
        contains('neogeo'),
      );
      expect(
        lib.classicFiles['orlegend.zip']!.sets['orlegend']!.keys,
        contains('pgm'),
      );
      for (final game in lib.classics) {
        for (final variant in game.sets.entries) {
          expect(variant.value[variant.key], isNotEmpty);
          expect(lib.classicFiles['${variant.key}.zip'], same(game));
        }
      }
    },
  );

  ArcadeTitle stub(String id, Map<String, List<String>> parts) => ArcadeTitle({
    'title': '测试街机',
    'original': 'Test',
    'genre': '测试',
    'year': '2026',
    'aliases': [],
    'sets': {id: parts},
  });
  final chips = [
    for (var i = 0; i < 3; i++) List.generate(1024, (j) => (i + j) % 256),
  ];
  List<String> crc(int n) => [getCrc32(chips[n]).toRadixString(16)];
  File zip(String id, List<int> indices) {
    final archive = Archive();
    for (final index in indices) {
      archive.add(
        ArchiveFile('part$index.bin', chips[index].length, chips[index]),
      );
    }
    return File('${root.path}/$id.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive));
  }

  test(
    'Recognize 25 FBA names, 2 board files and additional editions without claiming a valid set',
    () async {
      const ids =
          'dino kof2000 kof2001 kof2002 kof97 kof98 kof99 kov kov2 kov2nl kov2p kovassg kovplus kovsh kovshp kovytzy mslug mslug2 mslug3 mslug4 mslug5 mslugx neobombe punisher sfiii3';
      final dir = Directory('${root.path}/ROMS')..createSync();
      for (final id in '$ids neogeo pgm unknown'.split(' ')) {
        File('${dir.path}/${id.toUpperCase()}.ZIP').createSync();
      }
      File('${root.path}/Fbas.exe').createSync();
      final batch = await ArcadeFolder.scan(root, lib.classics);
      expect(batch.candidates, hasLength(25));
      expect(batch.ignored, ['unknown.zip']);
      for (final c in batch.candidates) {
        expect(c.game.fbneo[c.id], isNotNull);
      }
      expect(
        batch.candidates.singleWhere((c) => c.id == 'kovshxas').files,
        hasLength(3),
      );
      expect(
        batch.candidates.singleWhere((c) => c.id == 'mslug').files,
        hasLength(2),
      );
      expect(
        lib.classics.where((g) => g.matches('kovassg.zip')).single.id,
        'kovshxas',
      );
      expect(lib.classics.expand((g) => g.fbneo.keys), hasLength(117));
      expect(lib.classics.expand((g) => g.mame.keys), hasLength(1504));
      expect(lib.classicFiles['kof97pls.zip']!.title, '拳皇 97');
      expect(lib.classicFiles['kf2k2mp.zip']!.title, '拳皇 2002');
      final first = batch.candidates.first;
      await expectLater(
        cache.install(first.game, first.id, first.files),
        throwsFormatException,
      );
      expect(cache.base.listSync(), isEmpty);
    },
  );

  test(
    'Match one complete core profile, preserve the choice on reopen and keep originals',
    () async {
      final game = ArcadeTitle({
        'title': '测试',
        'original': 'Test',
        'genre': '测试',
        'year': '2026',
        'aliases': [],
        'sets': {
          'child': {'board': crc(0), 'child': crc(1)},
        },
        'fbneo': {
          'child': {'board': crc(1), 'child': crc(2)},
        },
      });
      final catalog = Library([], [], [], [game]);
      final main = zip('child', [2]);
      final board = zip('board', [0]);
      await expectLater(
        cache.install(game, 'child', [main, board]),
        throwsFormatException,
      );
      zip('board', [1]);
      final copy = await cache.install(game, 'child', [main, board]);
      expect((await catalog.local(copy.source)).fbneo, isTrue);
      expect((await catalog.local(copy.source)).title, '测试');
      await cache.remove(copy.digest, copy.source);
      expect(main.existsSync() && board.existsSync(), isTrue);
      final standalone = await cache.install(game, 'child', [
        zip('child', [0, 1]),
      ]);
      expect((await catalog.local(standalone.source)).fbneo, isFalse);
    },
  );

  test(
    'Normalize the old alias only in a verified copy and skip duplicate names or links',
    () async {
      final game = stub('kovshxas', {'kovshxas': crc(0)});
      final old = zip('kovassg', [0]);
      final copy = await cache.install(game, game.id, [old]);
      expect(copy.source, endsWith('kovshxas.zip'));
      expect(old.existsSync(), isTrue);
      zip('kovshxas', [1]);
      final folder = await ArcadeFolder.scan(root, [game]);
      expect(folder.candidates, isEmpty);
      expect(folder.ignored.single, contains('同名重复'));
    },
  );

  testWidgets(
    'Batch preview lists recognized versions on a narrow screen and keeps input untouched',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 560);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final game = lib.classicFiles['kovshp.zip']!;
      final candidate = (id: game.id, game: game, files: <File>[]);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArcadeBatch(
              folder: ArcadeFolder([candidate], ['unknown.zip']),
              cache: cache,
              copies: {},
              onInstall: (_, _, _) => fail('Unexpected installation'),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('校验并导入 1 项'), findsOneWidget);
      expect(find.textContaining('kovshp.zip · FBNeo'), findsOneWidget);
      await t.tap(find.text('校验并导入 1 项'));
      await t.pumpAndSettle();
      expect(find.textContaining('失败 1'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test('FBNeo error screen does not count as launching a game', () async {
    final file = zip('invaders', [1]);
    final machine = Machine(root);
    addTearDown(machine.close);
    final cart = await lib.local(file.path);
    expect(
      () => machine.load(
        Cartridge(
          cart.name,
          cart.title,
          cart.digest,
          cart.bytes,
          null,
          null,
          system: GameSystem.arcade,
          fbneo: true,
          sourcePath: file.path,
        ),
      ),
      throwsFormatException,
    );
    expect(machine.game, isNull);
    final original = lib.games.singleWhere(
      (g) => g.driver == 'invaders.zip',
    );
    machine.load(await lib.bundled(original));
    expect(machine.width, greaterThan(0));
  });

  test(
    'Split and full sets validate dependencies before copying. Removal preserves originals.',
    () async {
      final game = stub('child', {
        'neogeo': crc(0),
        'parent': crc(1),
        'child': crc(2),
      });
      final bios = zip('neogeo', [0]);
      final parent = zip('parent', [1]);
      final child = zip('child', [2]);
      await expectLater(
        cache.install(game, 'child', [child]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'missing',
            allOf(contains('neogeo.zip'), contains('parent.zip')),
          ),
        ),
      );
      await expectLater(
        cache.install(game, 'child', [
          child,
          zip('unrelated', [0]),
        ]),
        throwsFormatException,
      );
      await expectLater(
        cache.install(game, 'child', [
          child,
          parent,
          zip('neogeo', [1]),
        ]),
        throwsFormatException,
      );
      expect(cache.base.listSync(), isEmpty);
      zip('neogeo', [0]);
      final copy = await cache.install(game, 'child', [child, parent, bios]);
      expect(cache.owns(copy.digest, copy.source), isTrue);
      expect((await lib.local(copy.source)).digest, copy.digest);
      expect(File(copy.source).parent.listSync(), hasLength(3));
      expect(await cache.install(game, 'child', [child, parent, bios]), copy);
      final full = await cache.install(game, 'child', [
        zip('child', [0, 1, 2]),
      ]);
      await expectLater(
        cache.remove(copy.digest, child.path),
        throwsFormatException,
      );
      await cache.remove(copy.digest, copy.source);
      expect(File(copy.source).existsSync(), isFalse);
      for (final f in [child, bios, parent, File(full.source)]) {
        expect(f.existsSync(), isTrue);
      }
    },
  );

  test(
    'A parent ZIP can supply the board data but never the child chips',
    () async {
      for (final board in ['cchip', 'coh1000t', 'coh3002c']) {
        final game = stub('child', {
          board: crc(0),
          'parent': crc(1),
          'child': crc(2),
        });
        await expectLater(
          cache.install(game, 'child', [
            zip('child', [1]),
            zip('parent', [0, 1, 2]),
          ]),
          throwsFormatException,
        );
        final child = zip('child', [2]);
        final copy = await cache.install(game, 'child', [
          child,
          zip('parent', [0, 1]),
        ]);
        expect(File(copy.source).parent.listSync(), hasLength(2));
        await cache.remove(copy.digest, copy.source);
      }
    },
  );

  test(
    'A managed copy of the packaged original arcade game boots with MAME',
    () async {
      final homebrew = lib.games.singleWhere(
        (g) => g.driver == 'invaders.zip',
      );
      final data = (await lib.bundled(homebrew)).bytes;
      final original = File('${root.path}/invaders.zip')
        ..writeAsBytesSync(data);
      final game = stub('invaders', {
        'invaders': ZipDecoder()
            .decodeBytes(data)
            .files
            .map((f) => f.crc32!.toRadixString(16))
            .toList(),
      });
      final copy = await cache.install(game, 'invaders', [original]);
      final cartridge = await lib.local(copy.source);
      expect(cartridge.system, GameSystem.arcade);
      expect(cartridge.digest, homebrew.digest);
      final machine = Machine(root)..rewindSeconds = 0;
      addTearDown(machine.close);
      machine.load(cartridge);
      for (int i = 0; i < 150; i++) {
        machine.step((
          i == 100
              ? 4
              : i == 115
              ? 8
              : 0,
          0,
        ));
      }
      expect(machine.frames, 150);
      expect(machine.width, greaterThan(0));
    },
  );

  testWidgets(
    'Filter manufacturers, distinguish paid DLC and store-only classics',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1160, 720);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(StarArcade(storage: root, silent: true));
      await t.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await tap(find.text('经典街机'));
      await tap(find.byKey(const ValueKey('全部厂商')));
      await tap(find.text('卡普空').last);
      expect(find.textContaining('138 款资料'), findsOneWidget);
      await tap(find.byKey(const ValueKey('全部来源')));
      await tap(find.text('免费发行版').last);
      expect(find.textContaining('2 款资料'), findsOneWidget);
      expect(find.text('孙孙'), findsOneWidget);
      await tap(find.byKey(const ValueKey('全部来源')));
      await tap(find.text('全部来源').last);
      final search = find.descendant(
        of: find.byType(ClassicBrowser),
        matching: find.byType(TextField),
      );
      await t.enterText(search, 'gng.zip');
      await t.pumpAndSettle();
      await tap(find.text('魔界村'));
      expect(find.textContaining('付费内容'), findsOneWidget);
      expect(find.text('导入开玩'), findsOneWidget);
      await tap(find.byTooltip('返回列表'));
      await t.enterText(search, '能量宝石 2');
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('store-pstone2')));
      expect(find.text('Capcom Fighting Collection 2'), findsOneWidget);
      expect(find.text('导入开玩'), findsNothing);
      t.view.physicalSize = const Size(360, 560);
      await t.pumpAndSettle();
      await tap(find.byTooltip('返回列表'));
      expect(find.textContaining('仅发行版'), findsOneWidget);
      await tap(find.byTooltip('关闭经典街机'));
      expect(t.takeException(), isNull);
    },
  );

  test('Keep arcade downloads, Steam games and paid add-ons separate', () {
    final arcade = lib.online.where((g) => g.system == GameSystem.arcade);
    expect(arcade, hasLength(18));
    expect(arcade.map((g) => g.source!.page).toSet(), hasLength(18));
    for (final g in arcade) {
      expect(g.source!.page.host, 'www.mamedev.org');
      expect(g.source!.url, isNull);
      expect(lib.classicFiles.containsKey(g.file), isFalse);
    }
    for (final platform in ['windows', 'macos']) {
      final supported = lib.classics.where(
        (g) => steamAddress(g, SteamAction.install, platform) != null,
      );
      expect(supported, hasLength(platform == 'windows' ? 205 : 12));
      expect(
        supported.where((g) => g.free),
        hasLength(platform == 'windows' ? 2 : 0),
      );
      for (final g in supported) {
        expect(
          steamAddress(g, SteamAction.run, platform),
          'steam://run/${g.steam}',
        );
      }
    }
    final dlc = lib.classicFiles['gng.zip']!;
    expect(
      steamAddress(dlc, SteamAction.install, 'windows'),
      'steam://install/1515950',
    );
    expect(
      steamAddress(dlc, SteamAction.store, 'macos'),
      'https://store.steampowered.com/app/1556690/?l=schinese',
    );
    expect(steamAddress(dlc, SteamAction.run, 'macos'), isNull);
    for (final action in SteamAction.values) {
      expect(
        steamAddress(
          lib.classics.firstWhere((g) => g.steam == null),
          action,
          'windows',
        ),
        isNull,
      );
    }
  });

  testWidgets(
    'Open the selected MAME page directly from classics and allow cancellation',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1160, 720);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(StarArcade(storage: root, silent: true));
      await t.pumpAndSettle();
      await t.tap(find.text('经典街机'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(360, 560);
      await t.pumpAndSettle();
      await t.tap(find.text('原站下载 · 18'));
      await t.pumpAndSettle();
      final search = find.descendant(
        of: find.byType(ClassicBrowser),
        matching: find.byType(TextField),
      );
      await t.enterText(search, 'Gridlee');
      await t.pumpAndSettle();
      expect(find.textContaining('1 款来自 MAME'), findsOneWidget);
      final messenger = t.binding.defaultBinaryMessenger;
      final pages = <Map>[];
      messenger.setMockMethodCallHandler(Desktop.channel, (call) async {
        if (call.method == 'downloadPage') pages.add(call.arguments as Map);
        return false;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(Desktop.channel, null),
      );
      await t.tap(find.byKey(const ValueKey('site-gridlee')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 50 && find.text('外部浏览器').evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump();
      }
      if (Platform.isMacOS) {
        expect(pages.single['url'], 'https://www.mamedev.org/roms/gridlee/');
        expect(pages.single['mode'], 'arcade');
        expect(pages.single['hint'], contains('gridlee.zip'));
      }
      expect(find.text('选择 ZIP 开玩'), findsOneWidget);
      await t.tap(find.text('关闭'));
      await t.pumpAndSettle();
      expect(find.byType(ClassicBrowser), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Mac Steam actions use only compatible app IDs and report client errors',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1160, 720);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(StarArcade(storage: root, silent: true));
      await t.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await t.tap(target);
        await t.pumpAndSettle();
      }

      final messenger = t.binding.defaultBinaryMessenger;
      final requests = <Map>[];
      messenger.setMockMethodCallHandler(Desktop.channel, (call) async {
        if (call.method != 'steamGame') return false;
        requests.add(call.arguments as Map);
        return requests.length == 1;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(Desktop.channel, null),
      );
      await tap(find.text('经典街机'));
      await tap(find.byKey(const ValueKey('全部来源')));
      await tap(find.text('本机 Steam').last);
      expect(find.textContaining('12 款资料'), findsOneWidget);
      final search = find.descendant(
        of: find.byType(ClassicBrowser),
        matching: find.byType(TextField),
      );
      await t.enterText(search, 'zerowing.zip');
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('zerowing')));
      expect(requests, isEmpty);
      await tap(find.text('已拥有，Steam 安装'));
      expect(find.textContaining('请在客户端确认'), findsOneWidget);
      await tap(find.text('启动'));
      expect(find.textContaining('未能打开 Steam'), findsOneWidget);
      expect(requests, [
        {'action': 'install', 'app': 2011900},
        {'action': 'run', 'app': 2011900},
      ]);
      await tap(find.byTooltip('关闭经典街机'));
      expect(t.takeException(), isNull);
    },
    skip: !Platform.isMacOS,
  );

  testWidgets('Classic lookup from shelf, search, and compact layout', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1160, 720);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(StarArcade(storage: root, silent: true));
    await t.pumpAndSettle();
    Future<void> tap(Finder item) async {
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap(find.text('经典街机'));
    expect(find.textContaining('485 款资料'), findsOneWidget);
    await tap(find.text('合金弹头'));
    expect(find.textContaining('neogeo.zip'), findsOneWidget);
    expect(find.text('查看 Steam 发行版'), findsOneWidget);
    await tap(find.byTooltip('关闭经典街机'));
    await t.enterText(find.byType(TextField), '西游记');
    await t.pumpAndSettle();
    await tap(find.textContaining('经典街机匹配 2 款'));
    await tap(find.text('西游释厄传'));
    expect(find.textContaining('pgm.zip'), findsOneWidget);
    expect(find.text('IGS 经典街机合集'), findsOneWidget);
    t.view.physicalSize = const Size(360, 560);
    await t.pumpAndSettle();
    await tap(find.text('orlegndc.zip'));
    expect(find.textContaining('orlegend.zip、'), findsNothing);
    expect(find.textContaining('orlegend.zip'), findsWidgets);
    await tap(find.byTooltip('返回列表'));
    await tap(find.byTooltip('关闭经典街机'));
    expect(find.byType(ClassicBrowser), findsNothing);
    expect(t.takeException(), isNull);
  });
}
