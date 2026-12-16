import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'machine.dart';
import 'storage.dart';

Future<bool> confirm(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class SettingsPanel extends StatefulWidget {
  const SettingsPanel(this.prefs, {super.key});
  final Preferences prefs;
  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  Preferences get p => widget.prefs;
  final pad = Controller();
  String? listening, error;
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  void update(VoidCallback fn) {
    setState(() {
      fn();
      error = null;
      try {
        p.save();
      } on FileSystemException {
        error = '设置写入失败，请检查磁盘权限';
      }
    });
  }

  KeyEventResult capture(FocusNode node, KeyEvent e) {
    if (listening == null) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      final key = e.physicalKey;
      if (key == PhysicalKeyboardKey.escape) {
        setState(() => listening = null);
      } else if (Controller.reserved.contains(key) ||
          key == PhysicalKeyboardKey.numpadEnter) {
        setState(() => error = '这个按键已用于快捷操作，请换一个');
      } else {
        final taken = pad.bindings[key];
        if (taken != null && '${taken.$1}/${taken.$2}' != listening) {
          setState(
            () =>
                error = '已分配给 ${taken.$1 + 1}P ${Controller.buttons[taken.$2]}',
          );
        } else {
          update(() {
            p.keys[listening!] = key.usbHidUsage;
            listening = null;
          });
        }
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    pad.configure(p);
    Widget toggle(String label, bool v, ValueChanged<bool> change) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(label),
          value: v,
          onChanged: (v) => update(() => change(v)),
        );
    Widget binding(int i, MapEntry<int, String> entry) {
      final name = '$i/${entry.key}';
      final label = listening == name
          ? '请按键'
          : pad.keyLabel(i, entry.key) ?? '未设置';
      return OutlinedButton(
        onPressed: () {
          setState(() {
            listening = name;
            error = null;
          });
          focus.requestFocus();
        },
        child: Text('${entry.value}   $label'),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('游戏设置'),
      content: SizedBox(
        width: 510,
        child: Focus(
          focusNode: focus,
          onKeyEvent: capture,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toggle('CRT 扫描线', p.crt, (v) => p.crt = v),
              toggle('使用游戏原始像素比例', p.raw, (v) => p.raw = v),
              toggle('按住 A / B 自动连发', p.turbo, (v) => p.turbo = v),
              toggle('菜单音效', p.effects, (v) => p.effects = v),
              const SizedBox(height: 8),
              const Text('按住 R 倒带'),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [0, 5, 10, 30])
                    ChoiceChip(
                      label: Text(n == 0 ? '关闭' : '$n 秒'),
                      selected: p.rewind == n,
                      onSelected: (_) => update(() => p.rewind = n),
                    ),
                ],
              ),
              const Divider(height: 30),
              const Text('点击按键后重新绑定，Esc 取消。'),
              for (int i = 0; i < 2; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${i + 1}P 键盘',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (final e in Controller.buttons.entries) binding(i, e),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                '手柄  ·  A/B 操作，X/Y 在 FC 上连发，左肩选择或投币，右肩暂停。\nF5 快存   F8 快读   Tab 加速   F11 全屏   C 金手指（FC）',
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.orange)),
        TextButton(
          onPressed: () => update(() {
            p.keys.clear();
            listening = null;
          }),
          child: const Text('恢复默认按键'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    );
  }
}

class SlotsPanel extends StatefulWidget {
  const SlotsPanel(this.machine, {super.key});
  final Machine machine;
  @override
  State<SlotsPanel> createState() => _SlotsPanelState();
}

class _SlotsPanelState extends State<SlotsPanel> {
  Machine get m => widget.machine;
  final states = <String, Snapshot?>{};
  String? error;
  @override
  void initState() {
    super.initState();
    for (final key in ['auto', '1', '2', '3', '4', '5', 'backup']) {
      try {
        if (m.slot(key).existsSync()) {
          states[key] = Snapshot.read(
            m.slot(key),
            m.game!.digest,
            size: m.fixedStateSize,
          );
        }
      } on Object {
        states[key] = null;
      }
    }
  }

  void run(VoidCallback operation) {
    try {
      operation();
      Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    } on FileSystemException {
      setState(() => error = '无法读写存档，请检查磁盘权限。');
    }
  }

  Future<void> save(String key) async {
    if (states.containsKey(key) &&
        !await confirm(context, '覆盖存档 $key？', '原有进度将被当前画面替换。', '覆盖')) {
      return;
    }
    if (mounted) run(() => m.saveSlot(key));
  }

  Future<void> transfer(bool export) async {
    try {
      if (export) {
        final location = await getSaveLocation(
          suggestedName: '${m.game!.digest}.star',
        );
        if (location == null || !mounted) return;
        final data = m.capture().encode();
        await XFile.fromData(data).saveTo(location.path);
        if (mounted) Navigator.pop(context, true);
      } else {
        final file = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(label: '游戏存档', extensions: ['star', 'sav']),
          ],
        );
        if (file == null || !mounted) return;
        if (file.name.toLowerCase().endsWith('.sav')) {
          if (!await confirm(
            context,
            '导入电池存档？',
            '将备份当前进度，读取同一卡带的 .sav 并重新启动。',
            '导入',
          )) {
            return;
          }
          if (mounted) run(() => m.importBattery(File(file.path)));
        } else {
          run(
            () => m.restore(
              Snapshot.read(
                File(file.path),
                m.game!.digest,
                size: m.fixedStateSize,
              ),
            ),
          );
        }
      }
    } on Object {
      if (mounted) setState(() => error = '文件操作失败，请重新选择存档。');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget row(String key) {
      final snapshot = states[key];
      final title = switch (key) {
        'auto' => '自动存档',
        'backup' => '安全备份',
        '1' => '存档 1 · F5 / F8',
        _ => '存档 $key',
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            if (MediaQuery.sizeOf(context).width > 450) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 76,
                  height: 57,
                  child: snapshot == null
                      ? const ColoredBox(color: Colors.black26)
                      : Image.memory(
                          snapshot.thumbnail,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.none,
                        ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  Text(
                    snapshot == null
                        ? (states.containsKey(key) ? '文件损坏' : '暂无进度')
                        : snapshot.date.toString().substring(0, 16),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (int.tryParse(key) != null)
              IconButton(
                tooltip: '写入存档 $key',
                onPressed: () => save(key),
                icon: const Icon(Icons.save_outlined),
              ),
            IconButton(
              tooltip: '读取$title',
              onPressed: snapshot == null
                  ? null
                  : () => run(() => m.loadSlot(key, preview: snapshot)),
              icon: const Icon(Icons.play_circle_outline),
            ),
          ],
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('游戏存档'),
      content: SizedBox(
        width: 440,
        child: Column(
          children: [
            for (final key in ['auto', '1', '2', '3', '4', '5', 'backup'])
              row(key),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.orange)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => transfer(false), child: const Text('导入')),
        TextButton(
          onPressed: () => transfer(true),
          child: const Text('导出当前进度'),
        ),
        if (m.undo != null)
          TextButton(
            onPressed: () => run(() => m.restore(m.undo!)),
            child: const Text('撤销读档'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
