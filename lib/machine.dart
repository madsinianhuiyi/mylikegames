import 'dart:collection';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

import 'bindings.dart';
import 'library.dart';
import 'storage.dart';

Directory saveDirectory() {
  final env = Platform.environment;
  final root = Platform.isWindows
      ? env['APPDATA']!
      : path.join(env['HOME']!, 'Library', 'Application Support');
  return Directory(path.join(root, 'StarArcade', 'Flutter'));
}

class Controller {
  static final layout = <PhysicalKeyboardKey, (int, int)>{
    PhysicalKeyboardKey.keyW: (0, 16),
    PhysicalKeyboardKey.keyS: (0, 32),
    PhysicalKeyboardKey.keyA: (0, 64),
    PhysicalKeyboardKey.keyD: (0, 128),
    PhysicalKeyboardKey.keyJ: (0, 1),
    PhysicalKeyboardKey.keyK: (0, 256),
    PhysicalKeyboardKey.enter: (0, 8),
    PhysicalKeyboardKey.numpadEnter: (0, 8),
    PhysicalKeyboardKey.space: (0, 4),
    PhysicalKeyboardKey.arrowUp: (1, 16),
    PhysicalKeyboardKey.arrowDown: (1, 32),
    PhysicalKeyboardKey.arrowLeft: (1, 64),
    PhysicalKeyboardKey.arrowRight: (1, 128),
    PhysicalKeyboardKey.comma: (1, 1),
    PhysicalKeyboardKey.period: (1, 256),
    PhysicalKeyboardKey.slash: (1, 8),
    PhysicalKeyboardKey.keyM: (1, 4),
  };
  static const buttons = {
    16: '上',
    32: '下',
    64: '左',
    128: '右',
    1: 'B',
    256: 'A',
    4: '选择',
    8: '开始',
    2: 'Y / □ / MD A',
    65536: 'X / △ / MD Y',
    131072: 'L / L1 / MD X',
    2048: 'R / R1 / MD Z',
    4096: 'L2',
    8192: 'R2',
    512: '连发 B',
    1024: '连发 A',
  };

  // Flutter's key codes (KeyW, Digit1, etc.) survive release builds.
  static final _keyPrefix = RegExp(r'^(Key|Digit)(?=[A-Z0-9]$)');
  static final _keyLabels = <PhysicalKeyboardKey, String>{
    for (final entry in kWebToPhysicalKey.entries)
      entry.value: entry.key.replaceFirst(_keyPrefix, ''),
    PhysicalKeyboardKey.arrowUp: '↑',
    PhysicalKeyboardKey.arrowLeft: '←',
    PhysicalKeyboardKey.arrowDown: '↓',
    PhysicalKeyboardKey.arrowRight: '→',
    PhysicalKeyboardKey.space: '空格',
    PhysicalKeyboardKey.comma: ',',
    PhysicalKeyboardKey.period: '.',
    PhysicalKeyboardKey.slash: '/',
    PhysicalKeyboardKey.semicolon: ';',
    PhysicalKeyboardKey.quote: "'",
    PhysicalKeyboardKey.minus: '-',
    PhysicalKeyboardKey.equal: '=',
    PhysicalKeyboardKey.bracketLeft: '[',
    PhysicalKeyboardKey.bracketRight: ']',
    PhysicalKeyboardKey.backslash: '\\',
    PhysicalKeyboardKey.backquote: '`',
  };

  String? keyLabel(int player, int mask) {
    for (final entry in bindings.entries) {
      if (entry.value != (player, mask)) continue;
      final key = entry.key;
      return _keyLabels[key] ?? 'HID 0x${key.usbHidUsage.toRadixString(16)}';
    }
    return null;
  }

  static final reserved = {
    PhysicalKeyboardKey.keyP,
    PhysicalKeyboardKey.keyR,
    PhysicalKeyboardKey.keyC,
    PhysicalKeyboardKey.tab,
    PhysicalKeyboardKey.escape,
    PhysicalKeyboardKey.f5,
    PhysicalKeyboardKey.f8,
    PhysicalKeyboardKey.f11,
  };
  final bindings = {..._defaults};
  static final _defaults = {
    ...layout,
    PhysicalKeyboardKey.keyH: (0, 2),
    PhysicalKeyboardKey.keyY: (0, 65536),
    PhysicalKeyboardKey.keyQ: (0, 131072),
    PhysicalKeyboardKey.keyE: (0, 2048),
    PhysicalKeyboardKey.keyZ: (0, 4096),
    PhysicalKeyboardKey.keyX: (0, 8192),
    PhysicalKeyboardKey.keyN: (1, 2),
    PhysicalKeyboardKey.semicolon: (1, 65536),
    PhysicalKeyboardKey.bracketLeft: (1, 131072),
    PhysicalKeyboardKey.bracketRight: (1, 2048),
    PhysicalKeyboardKey.minus: (1, 4096),
    PhysicalKeyboardKey.equal: (1, 8192),
    PhysicalKeyboardKey.keyU: (0, 512),
    PhysicalKeyboardKey.keyI: (0, 1024),
    PhysicalKeyboardKey.keyO: (1, 512),
    PhysicalKeyboardKey.keyL: (1, 1024),
  };
  int tick = 0;
  bool turbo = false;
  final pads = [0, 0];
  void configure(Preferences prefs) {
    clear();
    turbo = prefs.turbo;
    final defaults = _defaults;
    bindings.clear();
    for (final entry in defaults.entries) {
      final (port, mask) = entry.value;
      if (entry.key == PhysicalKeyboardKey.numpadEnter) continue;
      final usage = prefs.keys['$port/$mask'];
      // A saved mapping can occupy a newly introduced default key.
      if (usage == null && prefs.keys.containsValue(entry.key.usbHidUsage)) {
        continue;
      }
      bindings[usage == null ? entry.key : PhysicalKeyboardKey(usage)] =
          entry.value;
    }
    bindings.putIfAbsent(PhysicalKeyboardKey.numpadEnter, () => (0, 8));
  }

  final Map<PhysicalKeyboardKey, (int, int)> held = {};
  final List<int> pulses = [0, 0];
  int startFrames = 0;

  void press(PhysicalKeyboardKey key, {bool demo = false}) {
    final mapping = bindings[key];
    if (mapping == null) return;
    final (port, mask) = mapping;
    final player = demo && (mask == 64 || mask == 128) ? 0 : port;
    held[key] = (player, mask);
    pulses[player] |= mask;
  }

  (int, int) sample() {
    for (final (player, mask) in held.values) {
      pulses[player] |= mask;
    }
    if (startFrames > 0) {
      pulses[0] |= 8;
      startFrames--;
    }
    int port(int i) {
      final mask = pulses[i] | pads[i];
      final repeat =
          (mask & 512 != 0 ? 1 : 0) |
          (mask & 1024 != 0 ? 256 : 0) |
          (turbo ? mask & 257 : 0);
      return (mask & 0xf9ff & ~repeat) |
          ((mask >> 7) & 1536) |
          (tick % 6 < 3 ? repeat : 0);
    }

    final result = (port(0), port(1));
    tick++;
    pulses[0] = pulses[1] = 0;
    return result;
  }

  void clear() {
    held.clear();
    pads[0] = pads[1] = tick = 0;
    pulses[0] = pulses[1] = startFrames = 0;
  }
}

class Machine {
  Machine(this.storage);
  final Directory storage;
  final controller = Controller();
  final codes = <String>{};
  Cartridge? game;
  Profile? profile;
  Uint8List? _lastSave;
  int _refresh = 0;
  int frames = 0;
  double fps = 0;
  bool paused = false;

  final _history = Queue<(int, Uint8List)>();
  int rewindSeconds = 10;
  bool online = false;
  Snapshot? _restored;
  Uint8List? get restoredPixels => _restored?.pixels;
  int get width => _restored?.width ?? arcadeWidth();
  int get height => _restored?.height ?? arcadeHeight();
  bool get canSnapshot =>
      !online && stateSize > 0 && stateSize <= Snapshot.maxSize;
  Snapshot? undo;
  String? writeError;
  int _writeEpoch = 0;
  bool _writing = false;
  int get stateSize => arcadeStateSize();
  // mGBA can identify the save chip after the title screen. Its native
  // restore path checks the fixed part and the allowed RAM sizes separately.
  int? get fixedStateSize => game?.system == GameSystem.gba ? null : stateSize;
  File slot(String name) => Snapshot.slot(storage, game!.digest, name);
  Uint8List _serialize() {
    final n = stateSize;
    if (n < 1 || n > Snapshot.maxSize) {
      throw const FormatException('这张卡带不支持即时存档');
    }
    return using((arena) {
      final data = arena<Uint8>(n);
      if (!arcadeSnapshot(data, n)) throw const FormatException('即时存档失败');
      return Uint8List.fromList(data.asTypedList(n));
    });
  }

  void _restore(Uint8List state, int frame) {
    final ok = using((arena) {
      final ptr = arena<Uint8>(state.length);
      ptr.asTypedList(state.length).setAll(0, state);
      return arcadeRestore(ptr, state.length);
    });
    if (!ok) throw const FormatException('模拟器无法恢复该存档');
    frames = frame;
    _refresh = 0;
    _applyCodes();
  }

  Snapshot capture() {
    if (!canSnapshot || width == 0 || height == 0) {
      throw const FormatException('当前模式不支持存档');
    }
    return Snapshot(
      game!.digest,
      _serialize(),
      restoredPixels ??
          Uint8List.fromList(arcadePixels().asTypedList(width * height * 4)),
      frames,
      DateTime.now(),
      width: width,
      height: height,
    );
  }

  Snapshot? _pendingQuick;
  bool get hasQuick => _pendingQuick != null || slot('1').existsSync();
  static int _job = 0;
  Future<bool> quickSave() async {
    final next = capture();
    _pendingQuick = next;
    final file = slot('1');
    final temp = File('${file.path}.$pid.${++_job}.pending');
    try {
      await file.parent.create(recursive: true);
      if (_pendingQuick != next) return false;
      await temp.writeAsBytes(next.encode(), flush: true);
      if (_pendingQuick != next) {
        if (temp.existsSync()) temp.deleteSync();
        return false;
      }
      temp.renameSync(file.path);
      _pendingQuick = null;
      return true;
    } on FileSystemException {
      if (_pendingQuick != next) return false;
      rethrow;
    }
  }

  void flushQuick() {
    final pending = _pendingQuick;
    if (pending == null) return;
    replaceFile(slot('1'), pending.encode());
    _pendingQuick = null;
  }

  void saveSlot(String name) {
    replaceFile(slot(name), capture().encode());
    if (name == '1') _pendingQuick = null;
  }

  void loadSlot(String name, {Snapshot? preview}) {
    final pending = name == '1' ? _pendingQuick : null;
    restore(
      pending ??
          preview ??
          Snapshot.read(slot(name), game!.digest, size: fixedStateSize),
    );
    if (name == 'backup') clearCodes();
  }

  void restore(Snapshot value) {
    final fixed = fixedStateSize;
    if (value.digest != game!.digest ||
        value.state.isEmpty ||
        value.state.length > Snapshot.maxSize ||
        (fixed != null && value.state.length != fixed)) {
      throw const FormatException('存档版本不符');
    }
    final previous = capture();
    try {
      _restore(value.state, value.frames);
    } on FormatException {
      _restore(previous.state, previous.frames);
      rethrow;
    }
    undo = previous;
    _restored = value;
    controller.clear();
    _history.clear();
  }

  void importBattery(File source) {
    final memory = _memory;
    if (memory == null ||
        source.lengthSync() != memory.length ||
        path.basenameWithoutExtension(source.path).toUpperCase() !=
            game!.digest) {
      throw const FormatException('需要与卡带指纹、容量一致的 .sav 文件');
    }
    final bytes = source.readAsBytesSync();
    saveSlot('backup');
    undo = capture();
    memory.setAll(0, bytes);
    reset();
  }

  void configure(Preferences prefs) {
    rewindSeconds = prefs.rewind;
    if (rewindSeconds == 0) _history.clear();
    controller.configure(prefs);
  }

  bool rewind() {
    if (online || _history.isEmpty) return false;
    final (frame, data) = _history.removeLast();
    _restore(data, frame);
    _restored = null;
    arcadeStep(0, 0);
    frames++;
    return true;
  }

  void _remember() {
    if (rewindSeconds == 0 || online) return;
    final n = stateSize;
    if (n <= 0 || n > Snapshot.maxSize) return;
    final count = (48 * 1024 * 1024 ~/ n).clamp(1, rewindSeconds * 10);
    final interval = (fps * rewindSeconds / count).round().clamp(1, 1000000);
    if (frames % interval != 0) return;
    while (_history.length >= count) {
      _history.removeFirst();
    }
    _history.add((frames, _serialize()));
  }

  // A delayed checkpoint may finish after the user has switched games. Only
  // the UI isolate commits it, and only while its generation is still current.
  Future<void> _checkpoint() async {
    final memory = _memory;
    if (memory == null || _writing || listEquals(memory, _lastSave)) return;
    final bytes = Uint8List.fromList(memory);
    final epoch = _writeEpoch;
    final destination = saveFile;
    final temp = File('${destination.path}.$pid.${++_job}.pending');
    _writing = true;
    try {
      await storage.create(recursive: true);
      await temp.writeAsBytes(bytes, flush: true);
      if (epoch == _writeEpoch) {
        temp.renameSync(destination.path);
        _lastSave = bytes;
      } else if (temp.existsSync()) {
        temp.deleteSync();
      }
    } on FileSystemException {
      if (epoch == _writeEpoch) writeError = '后台电池存档写入失败';
    } finally {
      _writing = false;
    }
  }

  File get saveFile => File(path.join(storage.path, '${game!.digest}.sav'));

  Uint8List? get _memory {
    final size = arcadeSaveSize();
    if (size == 0 || arcadeSave() == nullptr) return null;
    return arcadeSave().asTypedList(size);
  }

  String _module(GameSystem system, {bool fbneo = false}) {
    final core = system == GameSystem.arcade && fbneo ? 'fbneo' : system.core;
    final exe = path.dirname(Platform.resolvedExecutable);
    final win = Platform.isWindows;
    final root = Platform.environment.containsKey('FLUTTER_TEST')
        ? Directory.current.path
        : win
        ? path.join(exe, 'data', 'flutter_assets')
        : path.join(
            exe,
            '..',
            'Frameworks',
            'App.framework',
            'Resources',
            'flutter_assets',
          );
    final file = path.normalize(
      path.join(
        root,
        'assets',
        'cores',
        win ? 'windows' : 'mac',
        '${core}_libretro.${win ? 'dll' : 'dylib'}',
      ),
    );
    if (!File(file).existsSync()) {
      throw FormatException('缺少 ${system.label} 模拟内核，请完整解压应用');
    }
    return file;
  }

  bool _openCore(Cartridge cart, Arena arena) {
    final system = Directory(
      path.join(storage.path, 'system', cart.system.name),
    )..createSync(recursive: true);
    final module = _module(cart.system, fbneo: cart.fbneo);
    final disk =
        cart.system == GameSystem.ps1 || cart.system == GameSystem.arcade;
    var file = cart.sourcePath ?? cart.name;
    if ((disk || cart.system == GameSystem.md) && cart.sourcePath == null) {
      // The PS-X executable is passed only to the emulator, never to the OS.
      final content = File(
        path.join(
          storage.path,
          'content',
          cart.digest,
          cart.system == GameSystem.ps1
              ? 'game.exe'
              : cart.system == GameSystem.md
              ? 'game.md'
              : path.basename(cart.name),
        ),
      );
      replaceFile(content, cart.bytes);
      for (final companion in cart.companions.entries) {
        replaceFile(
          File(path.join(content.parent.path, companion.key)),
          companion.value,
        );
      }
      file = content.path;
    }
    final Pointer<Uint8> data = disk
        ? nullptr
        : arena<Uint8>(cart.bytes.length);
    if (!disk) data.asTypedList(cart.bytes.length).setAll(0, cart.bytes);
    return arcadeOpenSystem(
      module.toNativeUtf8(allocator: arena),
      file.toNativeUtf8(allocator: arena),
      system.path.toNativeUtf8(allocator: arena),
      data,
      disk ? 0 : cart.bytes.length,
    );
  }

  void load(Cartridge cartridge, {bool network = false}) {
    close();
    try {
      final loaded = using((arena) {
        if (cartridge.system != GameSystem.fc) {
          if (network) throw const FormatException('局域网联机目前支持 FC');
          return _openCore(cartridge, arena);
        }
        final buffer = arena<Uint8>(cartridge.bytes.length);
        buffer.asTypedList(cartridge.bytes.length).setAll(0, cartridge.bytes);
        return arcadeLoad(
          cartridge.name.toNativeUtf8(allocator: arena),
          buffer,
          cartridge.bytes.length,
        );
      });
      if (!loaded || !arcadeRate().isFinite || arcadeRate() <= 0) {
        if (cartridge.system == GameSystem.arcade) {
          throw const FormatException('街机加载失败，请检查游戏版本、原文件名和依赖包');
        }
        throw FormatException(
          '${cartridge.system.label} 模拟器无法读取游戏，请检查文件格式和完整性',
        );
      }
      // This FBNeo build can report success while displaying its built-in
      // error screen. None of the packaged driver profiles has this mode.
      if (cartridge.fbneo &&
          arcadeWidth() == 640 &&
          arcadeHeight() == 480 &&
          arcadeStateSize() == 0) {
        throw const FormatException('FBNeo 未能启动，请在「经典街机」中重新校验游戏和配套 ZIP。');
      }
      fps = arcadeRate();
      game = cartridge;
      online = network;
      final memory = _memory;
      if (!online && memory != null && saveFile.existsSync()) {
        final data = saveFile.readAsBytesSync();
        // mGBA exposes its maximum buffer until the first save-chip access.
        final detecting =
            cartridge.system == GameSystem.gba &&
            memory.length == 131072 &&
            const [512, 8192, 32768, 65536].contains(data.length);
        if (data.length != memory.length && !detecting) {
          throw const FormatException('存档大小与卡带不符，已保留原文件');
        }
        memory.setAll(0, data);
        _lastSave = data;
      }
      profile = cartridge.exact;
      if (cartridge.system == GameSystem.gba) {
        // Let the cartridge select its actual SRAM and snapshot capacity.
        for (int i = 0; i < 60; i++) {
          arcadeStep(0, 0);
        }
      }
      _prime();
    } catch (_) {
      arcadeClose();
      game = null;
      rethrow;
    }
  }

  void _prime() {
    controller.clear();
    _history.clear();
    _restored = null;
    frames = 0;
    paused = false;
    if (game!.system == GameSystem.arcade && game!.sourcePath == null) {
      // Let the board boot before presenting the original game's coin screen.
      for (int frame = 0; frame < 720; frame++) {
        arcadeStep(0, 0);
      }
    }
    if (game!.demo) {
      for (int frame = 0; frame < 160; frame++) {
        arcadeStep(0, 0);
      }
    }
    arcadeStep(0, 0);
    _applyCodes();
  }

  void reset() {
    soundStop();
    arcadeReset();
    _prime();
  }

  void selectProfile(Profile? value) {
    if (game?.system != GameSystem.fc ||
        game?.exact != null ||
        value == profile) {
      return;
    }
    profile = value;
    codes.clear();
    _applyCodes();
  }

  void clearCodes() {
    if (codes.isEmpty) return;
    codes.clear();
    _applyCodes();
  }

  void toggle(String code, bool on) {
    if (profile?.cheats.containsKey(code) != true) return;
    if (on) {
      codes.add(code);
    } else {
      codes.remove(code);
    }
    _applyCodes();
  }

  void _applyCodes() {
    arcadeClear();
    using((arena) {
      for (final code in codes) {
        arcadeEnable(code.toNativeUtf8(allocator: arena));
      }
    });
    if (game!.demo) {
      _refresh =
          (codes.contains('0025:08') ? 4 : 0) |
          (codes.contains('0027:09') ? 16 : 0);
    }
  }

  void step([(int, int)? inputs]) {
    if (paused || game == null) return;
    if (_refresh != 0 && arcadeRam() != nullptr && arcadeRam()[0x29] == 0) {
      arcadeRam()[0x24] |= _refresh;
      _refresh = 0;
    }
    _remember();
    _restored = null;
    final (one, two) = inputs ?? controller.sample();
    arcadeStep(one, two);
    frames++;
    if (!online && frames % 600 == 0) _checkpoint();
  }

  void save() {
    if (game == null || online) return;
    _writeEpoch++;
    flushQuick();
    final memory = _memory;
    if (memory == null || listEquals(_lastSave, memory)) return;
    replaceFile(saveFile, memory);
    _lastSave = Uint8List.fromList(memory);
  }

  void close({bool persist = true}) {
    if (game == null) return;
    if (persist) {
      save();
    } else {
      _writeEpoch++;
      _pendingQuick = null;
    }
    arcadeClose();
    controller.clear();
    game = null;
    profile = null;
    _history.clear();
    _restored = null;
    undo = null;
    writeError = null;
    _lastSave = null;
    _refresh = 0;
    codes.clear();
  }
}
