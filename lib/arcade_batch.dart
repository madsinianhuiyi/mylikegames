import 'dart:io';

import 'package:flutter/material.dart';

import 'arcade.dart';

class ArcadeBatch extends StatefulWidget {
  const ArcadeBatch({
    super.key,
    required this.folder,
    required this.cache,
    required this.copies,
    required this.onInstall,
  });
  final ArcadeFolder folder;
  final ArcadeCache cache;
  final Map<String, String> copies;
  final void Function(String id, String digest, String source) onInstall;

  @override
  State<ArcadeBatch> createState() => _ArcadeBatchState();
}

class _ArcadeBatchState extends State<ArcadeBatch> {
  final _errors = <String, String>{};
  bool _busy = false, _stopping = false;
  String? _current;
  List<ArcadeCandidate> get _items => widget.folder.candidates;

  Future<void> _import() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _stopping = false;
    });
    for (final item in _items) {
      if (!mounted || _stopping) break;
      if (widget.copies.containsKey(item.id) || _errors.containsKey(item.id)) {
        continue;
      }
      setState(() => _current = item.id);
      try {
        final copy = await widget.cache.install(item.game, item.id, item.files);
        widget.onInstall(item.id, copy.digest, copy.source);
      } on FormatException catch (e) {
        _errors[item.id] = e.message;
      } on FileSystemException {
        _errors[item.id] = '读取或保存失败，请检查权限和磁盘空间。';
      } on Object {
        _errors[item.id] = '无法导入，请检查压缩包和版本。';
      }
    }
    if (mounted) {
      setState(() {
        _current = null;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _items.where((v) => widget.copies.containsKey(v.id)).length;
    final pending = _items.length - ready - _errors.length;
    final ignored = widget.folder.ignored;
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 600,
          height: 540,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '批量导入街机',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭批量导入',
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  '识别 ${_items.length} 个版本 · 已导入 $ready · 失败 ${_errors.length}',
                ),
                const SizedBox(height: 6),
                Text(
                  _items.isEmpty
                      ? '没找到可识别的游戏。请选择存放原名 ZIP 的文件夹或它的上级目录（含 roms）。'
                      : '自动匹配 MAME 或 FBNeo 并校验。只保存通过校验的副本，保留原文件。',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                if (ignored.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '跳过 ${ignored.length} 个未匹配或重复的 ZIP · ${ignored.take(3).join('、')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (_busy)
                  LinearProgressIndicator(value: 1 - pending / _items.length),
                Expanded(
                  child: ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Colors.white10),
                    itemBuilder: (_, i) {
                      final item = _items[i], id = item.id;
                      final digest = widget.copies[id], error = _errors[id];
                      final active = id == _current;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.game.title),
                        subtitle: Text(
                          error ?? '$id.zip · ${item.game.coreLabel(id)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: error == null
                                ? Colors.white60
                                : Colors.amber,
                          ),
                        ),
                        trailing: Text(
                          digest != null
                              ? '开玩  ›'
                              : active
                              ? '校验中'
                              : error == null
                              ? '待导入'
                              : '失败',
                          style: TextStyle(
                            color: digest != null
                                ? const Color(0xff7fe7bb)
                                : error == null
                                ? Colors.white70
                                : Colors.amber,
                          ),
                        ),
                        onTap: digest == null || _busy
                            ? null
                            : () => Navigator.pop(context, digest),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: _busy
                      ? OutlinedButton(
                          onPressed: _stopping
                              ? null
                              : () => setState(() => _stopping = true),
                          child: Text(_stopping ? '完成当前项后停止' : '停止导入'),
                        )
                      : pending > 0
                      ? FilledButton(
                          onPressed: _import,
                          child: Text('校验并导入 $pending 项'),
                        )
                      : FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('完成'),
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
