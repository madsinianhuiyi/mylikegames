import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'bindings.dart';
import 'desktop.dart';
import 'lan.dart';
import 'library.dart';
import 'machine.dart';
import 'panels.dart';
import 'storage.dart';

class Console extends StatefulWidget {
  const Console({
    super.key,
    required this.machine,
    required this.profiles,
    required this.silent,
    required this.prefs,
    this.lan,
  });
  final Machine machine;
  final List<Profile> profiles;
  final bool silent;
  final Preferences prefs;
  final LanGame? lan;
  @override
  State<Console> createState() => _ConsoleState();
}

class _ConsoleState extends State<Console> with SingleTickerProviderStateMixin {
  Machine get machine => widget.machine;
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  late final String _title;
  late bool _muted;
  bool _inactive = false, _dialog = false, _leaving = false;
  Duration _previous = Duration.zero;
  double _pending = 0;
  final _frame = ValueNotifier<ui.Image?>(null);
  bool _rendering = false, _rerender = false;
  final watch = Stopwatch();
  late final PadPoller pads;
  late final String id;
  Preferences get prefs => widget.prefs;
  LanGame? get lan => widget.lan;
  bool _fast = false, _back = false, _full = false, _showBar = true;
  Timer? _hide;
  int _recorded = 0;
  bool get blocked => lan?.remotePaused == true || lan?.disconnected == true;
  void _network() {
    if (!mounted || _leaving) return;
    setState(() {});
    _sync();
    _reveal();
  }

  void _pad(int a, int b, int pressed) {
    if (_leaving || _inactive || _dialog) return;
    if (pressed & 2048 != 0) {
      _pause();
      return;
    }
    if (machine.paused || blocked) {
      if (pressed & 1 != 0) {
        _pause();
      } else {
        Desktop.navigate(pressed);
      }
      return;
    }
    if (_playing) {
      int mapPad(int buttons) => _fc
          ? buttons & 2047
          : (buttons & 511) |
                (buttons & 512 != 0 ? 2 : 0) |
                (buttons & 1024 != 0 ? 65536 : 0);
      machine.controller.pads[0] = mapPad(a);
      machine.controller.pads[1] = mapPad(b);
    }
  }

  bool get _playing =>
      !blocked && !_inactive && !_dialog && !_leaving && !machine.paused;

  @override
  void initState() {
    super.initState();
    _title = machine.game!.title;
    id = machine.game!.digest;
    _muted = widget.silent || prefs.muted;
    pads = PadPoller(context, _pad, silent: widget.silent, play: true);
    lan?.addListener(_network);
    _ticker = createTicker(_tick);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (_leaving) return;
        final inactive = state != AppLifecycleState.resumed;
        if (inactive == _inactive) return;
        setState(() => _inactive = inactive);
        lan?.pause(inactive || machine.paused);
        _sync();
        if (inactive) _save(exit: true);
      },
      onExitRequested: () async => _leaving || _save(exit: true)
          ? ui.AppExitResponse.exit
          : ui.AppExitResponse.cancel,
    );
    _render();
    _sync();
  }

  void _sync() {
    if (_playing) {
      watch.start();
      if (!_ticker.isActive) {
        _previous = Duration.zero;
        _pending = 0;
        _ticker.start();
        _audio();
      }
    } else {
      watch.stop();
      _fast = _back = false;
      _ticker.stop();
      machine.controller.clear();
      soundStop();
    }
  }

  void _audio() {
    if (_muted || !_playing || _fast || _back) {
      soundStop();
      return;
    }
    if (!soundStart()) {
      _muted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('音频设备不可用，游戏已静音。')));
        }
      });
    }
  }

  void _render() {
    final width = machine.width, height = machine.height;
    if (width == 0 || height == 0) return;
    if (_rendering) {
      _rerender = true;
      return;
    }
    _rendering = true;
    ui.decodeImageFromPixels(
      machine.restoredPixels ?? arcadePixels().asTypedList(width * height * 4),
      width,
      height,
      ui.PixelFormat.bgra8888,
      (image) {
        _rendering = false;
        if (!mounted || _leaving) {
          image.dispose();
          return;
        }
        final previous = _frame.value;
        _frame.value = image;
        previous?.dispose();
        if (_rerender) {
          _rerender = false;
          _render();
        }
      },
    );
  }

  void _tick(Duration elapsed) {
    if (!_playing) return;
    _pending += ((elapsed - _previous).inMicroseconds * machine.fps / 1000000)
        .clamp(0.0, 4.0);
    _previous = elapsed;
    if (_pending < 1) return;
    try {
      while (_pending >= 1) {
        _pending--;
        if (_back) {
          machine.rewind();
        } else if (lan != null) {
          final keys = lan!.next(() => machine.controller.sample().$1);
          if (keys == null) {
            _pending = 0;
            break;
          }
          machine.step(keys);
        } else {
          for (int i = 0; i < (_fast ? 3 : 1); i++) {
            machine.step();
          }
        }
      }
      _render();
      if (machine.writeError != null) {
        machine.writeError = null;
        _saveError();
      }
    } on FormatException catch (e) {
      _notice(e.message);
      machine.rewindSeconds = 0;
      _back = false;
      _audio();
    }
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(duration: const Duration(seconds: 2), content: Text(text)),
      );
  }

  void _saveError() {
    if (!mounted || _leaving) return;
    setState(() => machine.paused = true);
    _sync();
    _notice('存档写入失败，请检查磁盘空间和权限后重试。');
  }

  bool _save({bool exit = false}) {
    try {
      if (machine.game == null) return true;
      machine.save();
      if (exit && machine.canSnapshot) machine.saveSlot('auto');
      final seconds = watch.elapsed.inSeconds;
      prefs.times[id] = (prefs.times[id] ?? 0) + seconds - _recorded;
      _recorded = seconds;
      prefs.save();
      return true;
    } on FileSystemException {
      _saveError();
      return false;
    } on FormatException catch (e) {
      _notice(e.message);
      return false;
    }
  }

  Future<void> _offerExit() async {
    _dialog = true;
    _sync();
    final leave = await confirm(
      context,
      '进度保存失败',
      '可以取消后导出当前进度，直接退出会丢失尚未保存的进度。',
      '放弃本次进度',
    );
    if (!mounted) return;
    _dialog = false;
    if (leave) {
      _leave(persist: false);
    } else {
      _sync();
    }
  }

  void _home() {
    if (_leaving || _dialog) return;
    if (!_save(exit: true)) {
      _offerExit();
      return;
    }
    _leave();
  }

  void _leave({bool persist = true}) {
    _leaving = true;
    _sync();
    _hide?.cancel();
    if (_full) Desktop.fullscreen(false);
    lan?.removeListener(_network);
    lan?.close();
    machine.close(persist: persist);
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.pop(context);
  }

  void _pause() {
    if (_leaving || _dialog) return;
    setState(() => machine.paused = !machine.paused);
    lan?.pause(machine.paused);
    _sync();
    _reveal();
    if (machine.paused) _save();
  }

  void _start() {
    if (machine.paused) {
      _pause();
    } else {
      machine.controller.startFrames = 3;
    }
  }

  Future<void> _modal(Future<void> Function() action) async {
    if (_dialog || _leaving) return;
    _dialog = true;
    _sync();
    lan?.pause(true);
    try {
      await action();
    } on FileSystemException {
      _saveError();
    } on FormatException catch (e) {
      _notice(e.message);
    } finally {
      if (mounted && !_leaving) {
        setState(() => _dialog = false);
        lan?.pause(machine.paused || _inactive);
        _render();
        _sync();
        _reveal();
      }
    }
  }

  void _reset() => _modal(() async {
    if (!await confirm(context, '重新开始游戏？', '会先保留一份安全备份，可以在游戏存档里找回。', '重新开始') ||
        !mounted) {
      return;
    }
    if (machine.canSnapshot) machine.saveSlot('backup');
    machine.reset();
  });
  void _slots() => _modal(() async {
    // Keep export accessible even when the local save directory is read-only.
    try {
      machine.flushQuick();
    } on FileSystemException {
      _notice('快存尚未写入，可选择导出当前进度。');
    }
    await showDialog<bool>(
      context: context,
      builder: (_) => SlotsPanel(machine),
    );
  });
  void _settings() => _modal(() async {
    await showDialog<void>(
      context: context,
      builder: (_) => SettingsPanel(prefs),
    );
    machine.configure(prefs);
  });
  void _cheats() => _modal(() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CheatPanel(machine: machine, profiles: widget.profiles),
    );
    if (machine.profile != null) {
      prefs.profiles[id] = machine.profile!.title;
    } else {
      prefs.profiles.remove(id);
    }
    prefs.save();
  });
  Future<void> _quick(bool load) async {
    try {
      if (load) {
        if (!machine.hasQuick) {
          _notice('存档 1 还是空的，按 F5 保存。');
          return;
        }
        machine.loadSlot('1');
        _render();
        _notice('已读取存档 1，可在游戏存档里撤销。');
      } else {
        if (await machine.quickSave() && mounted && !_leaving) {
          _notice('已保存到存档 1');
        }
      }
    } on FileSystemException {
      _saveError();
    } on FormatException catch (e) {
      _notice(e.message);
    }
  }

  Future<void> _fullscreen() async {
    final result = await Desktop.fullscreen(!_full);
    if (!mounted || _leaving) return;
    setState(() => _full = result);
    _reveal();
  }

  void _reveal() {
    if (!_showBar) setState(() => _showBar = true);
    _hide?.cancel();
    if (_full && _playing) {
      _hide = Timer(const Duration(seconds: 3), () {
        if (mounted && _playing) setState(() => _showBar = false);
      });
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (_dialog || _leaving) return KeyEventResult.ignored;
    final key = event.physicalKey;
    if (Controller.reserved.contains(key)) {
      if (event is KeyDownEvent) {
        if (key == PhysicalKeyboardKey.keyP ||
            key == PhysicalKeyboardKey.escape) {
          _pause();
        } else if (key == PhysicalKeyboardKey.f11) {
          _fullscreen();
        } else if (lan == null) {
          if (key == PhysicalKeyboardKey.keyC && _fc) _cheats();
          if (key == PhysicalKeyboardKey.f5 || key == PhysicalKeyboardKey.f8) {
            _quick(key == PhysicalKeyboardKey.f8);
          }
        }
      }
      if (_playing &&
          lan == null &&
          (key == PhysicalKeyboardKey.tab || key == PhysicalKeyboardKey.keyR) &&
          event is! KeyRepeatEvent) {
        setState(() {
          if (key == PhysicalKeyboardKey.tab) {
            _fast = event is KeyDownEvent;
          } else {
            _back = event is KeyDownEvent && machine.rewindSeconds > 0;
          }
        });
        _audio();
      }
      return KeyEventResult.handled;
    }
    final button = machine.controller.bindings[key];
    if (button == null) return KeyEventResult.ignored;
    if (event is KeyUpEvent) machine.controller.held.remove(key);
    if (event is KeyDownEvent) {
      if (machine.paused && button.$2 == 8) {
        _pause();
      } else if (_playing) {
        machine.controller.press(key, demo: machine.game!.demo);
      }
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    pads.dispose();
    _hide?.cancel();
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.value?.dispose();
    _frame.dispose();
    if (!_leaving) {
      lan?.removeListener(_network);
      lan?.close();
      try {
        machine.close();
      } on FileSystemException {
        arcadeClose();
      }
    }
    super.dispose();
  }

  Widget _overlay() {
    final lost = lan?.disconnected == true;
    return ColoredBox(
      color: const Color(0xa6000000),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 425),
            child: Material(
              color: const Color(0xf5182034),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      lost
                          ? '连接已断开'
                          : blocked
                          ? '等待对方继续'
                          : '游戏已暂停',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!lost && !_inactive && (!blocked || machine.paused))
                      FilledButton.icon(
                        autofocus: true,
                        onPressed: _pause,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('继续游戏'),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (lan == null) ...[
                          TextButton.icon(
                            onPressed: _slots,
                            icon: const Icon(Icons.save_outlined),
                            label: const Text('游戏存档'),
                          ),
                          if (_fc)
                            TextButton.icon(
                              onPressed: _cheats,
                              icon: const Icon(Icons.bolt),
                              label: const Text('金手指'),
                            ),
                          TextButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.refresh),
                            label: const Text('重新开始'),
                          ),
                        ],
                        if (!lost)
                          TextButton.icon(
                            onPressed: _settings,
                            icon: const Icon(Icons.tune),
                            label: const Text('按键与画面'),
                          ),
                        TextButton.icon(
                          onPressed: _home,
                          icon: const Icon(Icons.home_outlined),
                          label: const Text('回到游戏库'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get _fc => machine.game?.system == GameSystem.fc;

  double get _aspect {
    final w = machine.width, h = machine.height;
    if (w <= 0 || h <= 0) return 4 / 3;
    if (prefs.raw || machine.game?.system.handheld == true) return w / h;
    if (machine.game?.system == GameSystem.arcade && w < h) return 3 / 4;
    return 4 / 3;
  }

  String _keyGuide(int player) {
    String name(int mask) => machine.controller.keyLabel(player, mask) ?? '—';

    final dir = [16, 64, 32, 128].map(name).join();
    final system = machine.game?.system;
    final buttons = switch (system) {
      GameSystem.md => '${name(2)}/${name(1)}/${name(256)} A/B/C',
      GameSystem.ps1 =>
        '${name(1)}/${name(256)}/${name(2)}/${name(65536)} ×○□△',
      GameSystem.sfc || GameSystem.arcade =>
        '${name(1)}/${name(256)}/${name(2)}/${name(65536)} B/A/Y/X',
      _ => '${name(1)} / ${name(256)}',
    };
    final shoulders = _fc || system == GameSystem.md || system == GameSystem.gb
        ? ''
        : '   ${name(131072)}/${name(2048)} L/R';
    final select = system == GameSystem.md
        ? ''
        : '    ${name(4)} ${system == GameSystem.arcade ? "投币" : "选择"}';
    return '${player + 1}P   $dir 移动    $buttons$shoulders$select    ${name(8)} 开始';
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 740;
    final controls = [
      IconButton(
        tooltip: machine.paused ? '继续' : '暂停',
        onPressed: _pause,
        icon: Icon(machine.paused ? Icons.play_arrow : Icons.pause),
      ),
      if (lan == null) ...[
        IconButton(
          tooltip: '重新开始',
          onPressed: _reset,
          icon: const Icon(Icons.replay),
        ),
        IconButton(
          tooltip: '游戏存档',
          onPressed: _slots,
          icon: const Icon(Icons.save_outlined),
        ),
        if (_fc)
          IconButton(
            tooltip: '金手指',
            onPressed: _cheats,
            icon: Badge(
              isLabelVisible: machine.codes.isNotEmpty,
              label: Text(machine.codes.length.toString()),
              child: const Icon(Icons.bolt_rounded, color: Color(0xffffc560)),
            ),
          ),
      ],
      IconButton(
        tooltip: _muted ? '开启声音' : '静音',
        onPressed: () {
          setState(() => prefs.muted = _muted = !_muted);
          _audio();
        },
        icon: Icon(
          _muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
        ),
      ),
      IconButton(
        tooltip: '按键与画面',
        onPressed: _settings,
        icon: const Icon(Icons.tune),
      ),
      IconButton(
        tooltip: _full ? '退出全屏' : '全屏',
        onPressed: _fullscreen,
        icon: Icon(_full ? Icons.fullscreen_exit : Icons.fullscreen),
      ),
      FilledButton.icon(
        onPressed: _start,
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(machine.paused ? '继续' : '开始'),
      ),
    ];
    final header = ColoredBox(
      color: const Color(0xf0111522),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: '返回游戏库',
                  onPressed: _home,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    lan == null
                        ? _title
                        : '$_title  ·  联机 ${lan!.host ? 1 : 2}P',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!compact) ...controls,
              ],
            ),
          ),
          if (compact)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: controls),
            ),
        ],
      ),
    );
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: Scaffold(
        body: SafeArea(
          child: MouseRegion(
            onHover: (_) => _reveal(),
            cursor: _showBar ? MouseCursor.defer : SystemMouseCursors.none,
            child: Column(
              children: [
                if (!_full) header,
                Expanded(
                  child: ColoredBox(
                    color: Colors.black,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: AspectRatio(
                            aspectRatio: _aspect,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  child: ValueListenableBuilder<ui.Image?>(
                                    valueListenable: _frame,
                                    builder: (_, image, _) => RawImage(
                                      image: image,
                                      fit: BoxFit.fill,
                                      filterQuality: FilterQuality.none,
                                    ),
                                  ),
                                ),
                                if (prefs.crt)
                                  const IgnorePointer(
                                    child: RepaintBoundary(
                                      child: CustomPaint(painter: _Scanlines()),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (_fast || _back)
                          Positioned(
                            bottom: 16,
                            right: 16,
                            child: Chip(
                              label: Text(_back ? '◀◀  倒带' : '▶▶  3 倍速'),
                            ),
                          ),
                        if (machine.paused || _inactive || blocked) _overlay(),
                        if (_full && _showBar)
                          Align(alignment: Alignment.topCenter, child: header),
                      ],
                    ),
                  ),
                ),
                if (!_full && MediaQuery.sizeOf(context).height > 400)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!compact &&
                            MediaQuery.sizeOf(context).height >= 500)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                [
                                  _keyGuide(0),
                                  if (lan == null &&
                                      machine.game?.system.handheld != true)
                                    _keyGuide(1),
                                ].join('       '),
                              ),
                            ),
                          ),
                        Text(
                          lan != null
                              ? '使用本机 1P 按键  ·  P 暂停双方游戏'
                              : compact
                              ? 'P 暂停    F5 快存    F8 快读    F11 全屏'
                              : 'P / Esc 暂停      F5 快存      F8 快读      Tab 加速      R 倒带      ${_fc ? 'C 金手指      ' : ''}F11 全屏',
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Scanlines extends CustomPainter {
  const _Scanlines();
  @override
  void paint(Canvas canvas, ui.Size size) {
    final ink = Paint()..color = const Color(0x47000000);
    for (double y = 0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), ink);
    }
  }

  @override
  bool shouldRepaint(_Scanlines oldDelegate) => false;
}

class CheatPanel extends StatefulWidget {
  const CheatPanel({super.key, required this.machine, required this.profiles});
  final Machine machine;
  final List<Profile> profiles;
  @override
  State<CheatPanel> createState() => _CheatPanelState();
}

class _CheatPanelState extends State<CheatPanel> {
  String? error;
  bool backedUp = false;
  void change(String code, bool on) {
    final m = widget.machine;
    if (on && !backedUp) {
      try {
        m.saveSlot('backup');
        backedUp = true;
      } on Object {
        setState(() => error = '安全备份失败，未启用金手指。');
        return;
      }
    }
    setState(() => m.toggle(code, on));
  }

  @override
  Widget build(BuildContext context) {
    final machine = widget.machine;
    final game = machine.game!;
    final suggestion = widget.profiles
        .where((profile) => profile.title == game.suggestion)
        .firstOrNull;
    return AlertDialog(
      title: const Text('金手指'),
      scrollable: true,
      content: SizedBox(
        width: 410,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (game.exact != null)
              Text('精确匹配  ·  ${game.exact!.title}')
            else ...[
              const Text('未匹配到相同版本。可手动试用，汉化版效果可能不同。'),
              if (suggestion != null)
                TextButton(
                  onPressed: () =>
                      setState(() => machine.selectProfile(suggestion)),
                  child: Text('试用 ${suggestion.title}'),
                ),
              DropdownButton<Profile>(
                isExpanded: true,
                value: machine.profile,
                hint: const Text('选择游戏版本'),
                menuMaxHeight: 320,
                items: [
                  for (final profile in widget.profiles)
                    DropdownMenuItem(
                      value: profile,
                      child: Text(
                        profile.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => machine.selectProfile(value)),
              ),
            ],
            if (error != null) Text(error!),
            if (machine.profile != null)
              for (final item in machine.profile!.cheats.entries)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.value),
                  value: machine.codes.contains(item.key),
                  onChanged: (value) => change(item.key, value),
                ),
          ],
        ),
      ),
      actions: [
        if (machine.codes.isNotEmpty)
          TextButton(
            onPressed: () => setState(machine.clearCodes),
            child: const Text('全部关闭'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    );
  }
}
