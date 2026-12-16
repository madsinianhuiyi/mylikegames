import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';
import 'package:star_arcade/console.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';
import 'package:star_arcade/main.dart';
import 'package:star_arcade/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Library lib;
  late Directory root;
  setUpAll(() async {
    lib = await Library.load();
  });
  setUp(() {
    root = Directory.systemTemp.createTempSync('star-exp-');
  });
  tearDown(() {
    root.deleteSync(recursive: true);
  });
  test('Search ranks names and common aliases ahead of partial hits', () {
    for (final q in ['魂斗罗', '魂鬥羅', 'Hun Dou Luo', 'hdl', 'Contra']) {
      expect(lib.search(q, false).first.title, '魂斗罗', reason: q);
    }
    for (final q in [
      '超级玛丽',
      '超級瑪麗',
      'chaojimali',
      'cjml',
      'Super Mario Bros.',
    ]) {
      expect(lib.search(q, false).first.title, '超级马里奥兄弟', reason: q);
    }
    expect(lib.search('松鼠大战2', false).single.title, '松鼠大作战2');
    expect(lib.search('热血篮球', true).single.title, contains('街头篮球'));
    final variants = lib
        .search('俄罗斯方块', false)
        .where((g) => g.title == '俄罗斯方块');
    expect(variants.map((g) => g.version).toSet(), hasLength(2));
    expect(lib.games.where((e) => e.coop), isNotEmpty);
    expect(lib.games.map((e) => e.genre).toSet().length, greaterThan(8));
  });
  test(
    'No battery required for a snapshot, restore, undo, rewind or corrupt file rejection',
    () async {
      final machine = Machine(root);
      addTearDown(machine.close);
      final cartridge = await lib.bundled(lib.search('魂斗罗', false).first);
      machine.load(cartridge);
      expect(arcadeSaveSize(), 0);
      for (int i = 0; i < 90; i++) {
        machine.step();
      }
      final ram = Uint8List.fromList(arcadeRam().asTypedList(2048));
      machine.saveSlot('1');
      machine.saveSlot('auto');
      final first = Snapshot.read(machine.slot('1'), cartridge.digest);
      expect(first.thumbnail.take(4), [137, 80, 78, 71]);
      machine.close();
      machine.load(cartridge);
      machine.loadSlot('auto');
      expect(machine.frames, 90);
      expect(arcadeRam().asTypedList(2048), ram);
      for (int i = 0; i < 31; i++) {
        machine.step();
      }
      expect(machine.rewind(), true);
      expect(machine.frames, lessThanOrEqualTo(121));
      machine.step();
      machine.step();
      final before = machine.frames;
      machine.loadSlot('1');
      expect(machine.frames, 90);
      machine.restore(machine.undo!);
      expect(machine.frames, before);
      expect(
        () => Snapshot.read(machine.slot('1'), demoHash),
        throwsFormatException,
      );
      final damaged = machine.slot('1').readAsBytesSync();
      damaged[800] ^= 1;
      machine.slot('1').writeAsBytesSync(damaged);
      expect(() => machine.loadSlot('1'), throwsFormatException);
      expect(machine.frames, before);
      expect(Snapshot.read(machine.slot('auto'), cartridge.digest).frames, 90);
    },
  );
  test(
    'Custom keyboard, turbo, histories, favorites and settings survive restart',
    () {
      final prefs = Preferences(root);
      prefs.keys['1/256'] = PhysicalKeyboardKey.keyZ.usbHidUsage;
      prefs.rewind = 30;
      prefs.crt = true;
      prefs.favorites.add('a');
      prefs.remember(prefs.recent, 'b', 8);
      prefs.save();
      final restored = Preferences(root);
      expect(restored.crt, true);
      expect(restored.favorites, contains('a'));
      expect(restored.recent, ['b']);
      expect(restored.rewind, 30);
      final input = Controller()..configure(restored);
      input.press(PhysicalKeyboardKey.keyZ);
      input.press(PhysicalKeyboardKey.keyU);
      expect(input.sample(), (1, 256));
      input.sample();
      input.sample();
      expect(input.sample(), (0, 256));
      input.clear();
      input.press(PhysicalKeyboardKey.period);
      expect(input.sample(), (0, 0));
    },
  );
  test(
    'Restoring a safety backup disables active cheats only after a successful load',
    () async {
      final m = Machine(root);
      addTearDown(m.close);
      m.load(await lib.bundled());
      m.toggle('0025:08', true);
      expect(() => m.loadSlot('backup'), throwsA(isA<FileSystemException>()));
      expect(m.codes, contains('0025:08'));
      m.clearCodes();
      m.saveSlot('backup');
      final preview = Snapshot.read(m.slot('backup'), demoHash);
      m.toggle('0025:08', true);
      m.step();
      m.loadSlot('backup', preview: preview);
      expect(m.codes, isEmpty);
      expect(m.frames, 0);
    },
  );
  test('Unreadable settings are backed up before new settings are saved', () {
    final file = Preferences(root).file;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('{broken');
    final prefs = Preferences(root);
    prefs.save();
    final backup = file.parent.listSync().whereType<File>().singleWhere(
      (f) => f.path.endsWith('.bak'),
    );
    expect(backup.readAsStringSync(), '{broken');
    expect(Preferences(root).rewind, 10);
  });
  test('Online play ignores the single player battery file', () async {
    final machine = Machine(root);
    addTearDown(machine.close);
    final demo = await lib.bundled();
    machine.load(demo);
    arcadeSave()[27] = 72;
    machine.close();
    machine.load(demo, network: true);
    arcadeSave()[27] = 120;
    machine.step((8, 0));
    expect(machine.capture, throwsFormatException);
    machine.close();
    machine.load(demo);
    expect(arcadeSave()[27], 72);
  });
  test(
    'Quick saves commit in order and an immediate exit keeps the latest frame',
    () async {
      final m = Machine(root);
      addTearDown(m.close);
      final demo = await lib.bundled();
      m.load(demo);
      m.step();
      final first = m.quickSave();
      m.step();
      m.step();
      final last = m.quickSave();
      m.step();
      m.loadSlot('1');
      expect(m.frames, 3);
      expect(await first, false);
      expect(await last, true);
      expect(Snapshot.read(m.slot('1'), demoHash).frames, 3);
      m.step();
      final closing = m.quickSave();
      m.close();
      await closing;
      m.load(demo);
      m.loadSlot('1');
      expect(m.frames, 4);
      final files = root.listSync(recursive: true).whereType<File>();
      expect(files.any((f) => f.path.endsWith('.pending')), isFalse);
    },
  );
  test(
    'Legacy battery import checks the filename and capacity and backs up the running game',
    () async {
      final m = Machine(root);
      addTearDown(m.close);
      m.load(await lib.bundled());
      arcadeSave()[27] = 42;
      final source = Directory.fromUri(root.uri.resolve('old/'))..createSync();
      final file = File.fromUri(source.uri.resolve('$demoHash.sav'));
      file.writeAsBytesSync([1, 2, 3]);
      expect(() => m.importBattery(file), throwsFormatException);
      final wrong = File.fromUri(source.uri.resolve('another.sav'));
      final data = Uint8List(arcadeSaveSize())..[27] = 50;
      wrong.writeAsBytesSync(data);
      expect(() => m.importBattery(wrong), throwsFormatException);
      file.writeAsBytesSync(data);
      m.importBattery(file);
      expect(arcadeSave()[27], 50);
      expect(m.slot('backup').existsSync(), isTrue);
      m.loadSlot('backup');
      expect(arcadeSave()[27], 42);
      expect(file.readAsBytesSync()[27], 50);
    },
  );
  testWidgets('Key guide and settings follow saved physical key bindings', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1160, 720);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(StarArcade(storage: root, silent: true));
    await t.pumpAndSettle();
    await t.tap(find.text('内置试玩'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(
      find.textContaining('WASD 移动    J / K    空格 选择    Enter 开始'),
      findsOneWidget,
    );
    expect(
      find.textContaining('↑←↓→ 移动    , / .    M 选择    / 开始'),
      findsOneWidget,
    );

    await t.tap(find.byTooltip('按键与画面'));
    await t.pumpAndSettle();
    expect(find.textContaining('未设置'), findsNothing);
    expect(find.text('选择   空格'), findsOneWidget);
    expect(find.text('上   ↑'), findsOneWidget);
    final button = find.text('B   J');
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pump();
    expect(find.text('B   请按键'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.digit7);
    await t.pump();
    expect(find.text('B   7'), findsOneWidget);
    await t.tap(find.text('完成'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(find.textContaining('WASD 移动    7 / K'), findsOneWidget);
    final pad = Controller()..configure(Preferences(root));
    expect(pad.keyLabel(0, 1), '7');
    await t.tap(find.byTooltip('返回游戏库'));
    await t.pumpAndSettle();
  });

  testWidgets('Exact launch, hotkeys, automatic resume and a narrow library', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 760);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(StarArcade(storage: root, silent: true));
    await t.pumpAndSettle();
    final search = find.byType(TextField);
    await t.enterText(search, '魂斗罗');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('收藏').first);
    await t.pumpAndSettle();
    expect(
      Preferences(root).favorites,
      contains(lib.search('魂斗罗', false).first.digest),
    );
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    final m = t.widget<Console>(find.byType(Console)).machine;
    expect(m.game!.title, '魂斗罗');
    for (int i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.sendKeyEvent(LogicalKeyboardKey.f5);
    final saved = m.frames;
    await t.pump(const Duration(milliseconds: 75));
    expect(m.frames, greaterThan(saved));
    await t.sendKeyEvent(LogicalKeyboardKey.f8);
    expect(m.frames, saved);
    await t.sendKeyEvent(LogicalKeyboardKey.keyP);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('游戏存档'));
    await t.pumpAndSettle();
    expect(find.text('存档 1 · F5 / F8'), findsOneWidget);
    await t.tap(find.text('关闭'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('重新开始'));
    await t.pumpAndSettle();
    expect(find.text('重新开始游戏？'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(m.frames, saved);
    await t.tap(find.byTooltip('返回游戏库'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(search).controller!.text, '魂斗罗');
    await t.tap(find.byTooltip('清空'));
    await t.pumpAndSettle();
    expect(find.text('继续游戏'), findsOneWidget);
    for (final w in [900, 760, 680, 650, 640, 450, 375, 360]) {
      t.view.physicalSize = Size(w.toDouble(), 450);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'width $w');
    }
    await t.tap(find.text('继续游戏'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(
      t.widget<Console>(find.byType(Console)).machine.frames,
      greaterThanOrEqualTo(saved),
    );
    await t.tap(find.byTooltip('返回游戏库'));
    await t.pumpAndSettle();
  });
}
