import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

import 'arcade.dart';
import 'arcade_batch.dart';
import 'downloads.dart';
import 'library.dart';
import 'panels.dart';
import 'storage.dart';

class ClassicBrowser extends StatefulWidget {
  const ClassicBrowser({
    super.key,
    required this.games,
    required this.official,
    required this.downloads,
    required this.root,
    required this.prefs,
    required this.query,
  });
  final List<ArcadeTitle> games;
  final List<Game> official;
  final GameDownloads downloads;
  final Directory root;
  final Preferences prefs;
  final String query;

  @override
  State<ClassicBrowser> createState() => _ClassicBrowserState();
}

class _ClassicBrowserState extends State<ClassicBrowser> {
  late final _search = TextEditingController(text: widget.query);
  late final _cache = ArcadeCache(widget.root);
  late final _copies = <String, String>{
    for (final e in widget.prefs.local.entries)
      if (_cache.owns(e.key, e.value) && File(e.value).existsSync())
        path.basenameWithoutExtension(e.value): e.key,
  };
  bool _busy = false;
  bool _showOfficial = false;
  final _officialSearch = TextEditingController();
  String? _steamStatus;
  bool _steamBusy = false;
  String? _error;
  ArcadeTitle? _selected;
  String _id = '';
  String _maker = '全部厂商', _source = '全部来源';
  late final _makers = [
    '全部厂商',
    '卡普空',
    ...widget.games
        .map((g) => g.maker)
        .toSet()
        .where((v) => v.isNotEmpty && v != '卡普空'),
  ];
  static const _sources = [
    '全部来源',
    '本机 Steam',
    '可导入 ZIP',
    'Steam 发行版',
    '免费发行版',
    '已导入',
    'FBNeo',
  ];
  bool _available(ArcadeTitle game) => switch (_source) {
    '可导入 ZIP' => game.canImport,
    'Steam 发行版' => game.steam != null,
    '本机 Steam' => game.steamOnDevice,
    '免费发行版' => game.free,
    'FBNeo' => game.fbneo.isNotEmpty,
    '已导入' => game.sets.keys.any(_copies.containsKey),
    _ => true,
  };

  Widget _filter(
    String value,
    List<String> options,
    ValueChanged<String> change,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff11192c),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: value == options.first
              ? Colors.white12
              : Theme.of(context).colorScheme.primary,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: ValueKey(options.first),
            isExpanded: true,
            value: value,
            icon: const Icon(Icons.expand_more_rounded, size: 18),
            dropdownColor: const Color(0xff1a2339),
            menuMaxHeight: 350,
            style: TextStyle(
              fontSize: 14,
              color: value == options.first
                  ? Colors.white
                  : Theme.of(context).colorScheme.primary,
            ),
            items: [
              for (final name in options)
                DropdownMenuItem(
                  value: name,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (next) {
              if (next != null) setState(() => change(next));
            },
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _officialSearch.dispose();
    _search.dispose();
    super.dispose();
  }

  void _select(ArcadeTitle? game) {
    final query = _search.text.trim().toLowerCase();
    setState(() {
      _selected = game;
      _steamStatus = null;
      _error = null;
      if (game != null) {
        _id =
            game.sets.keys
                .where((k) => query == k || query == '$k.zip')
                .firstOrNull ??
            game.sets.keys.where(_copies.containsKey).firstOrNull ??
            game.id;
      }
    });
  }

  void _register(String id, String digest, String source) {
    final prefs = widget.prefs;
    final oldSource = prefs.local[digest], oldSystem = prefs.systems[digest];
    prefs.local[digest] = source;
    prefs.systems[digest] = GameSystem.arcade.name;
    try {
      prefs.save();
    } on Object {
      if (oldSource == null) {
        prefs.local.remove(digest);
      } else {
        prefs.local[digest] = oldSource;
      }
      if (oldSystem == null) {
        prefs.systems.remove(digest);
      } else {
        prefs.systems[digest] = oldSystem;
      }
      rethrow;
    }
    _copies[id] = digest;
  }

  Future<void> _batch() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? play;
    try {
      final choice = await getDirectoryPath(confirmButtonText: '扫描街机 ZIP');
      if (choice == null || !mounted) return;
      final folder = await ArcadeFolder.scan(Directory(choice), widget.games);
      if (!mounted) return;
      play = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ArcadeBatch(
          folder: folder,
          cache: _cache,
          copies: _copies,
          onInstall: _register,
        ),
      );
    } on Object {
      _error = '无法扫描该文件夹，请检查读取权限。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && play != null) Navigator.pop(context, play);
  }

  Future<void> _import(ArcadeTitle game) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selected = await openFiles(
        acceptedTypeGroups: [
          const XTypeGroup(label: '街机 ZIP', extensions: ['zip']),
        ],
      );
      if (selected.isEmpty || !mounted) return;
      final copy = await _cache.install(
        game,
        _id,
        selected.map((x) => File(x.path)).toList(),
      );
      _register(_id, copy.digest, copy.source);
      if (mounted) Navigator.pop(context, copy.digest);
    } on FormatException catch (e) {
      _error = e.message;
    } on Object {
      _error = '导入失败，请检查 ZIP 是否完好、磁盘空间和读写权限。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String digest) async {
    if (_busy ||
        !await confirm(
          context,
          '移除导入副本？',
          '仅移除游戏厅为 $_id.zip 保存的副本和它的配套包，保留原文件、存档和收藏。',
          '移除',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prefs = widget.prefs;
      await _cache.remove(digest, prefs.local[digest]!);
      prefs.local.remove(digest);
      prefs.systems.remove(digest);
      _copies.remove(_id);
      prefs.save();
    } on Object {
      _error = '无法移除副本或保存设置，请检查目录权限。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _steam(ArcadeTitle game, SteamAction action) async {
    if (_steamBusy || _busy) return;
    setState(() {
      _steamBusy = true;
      _steamStatus = null;
    });
    var opened = false;
    try {
      opened = await openSteamEdition(game, action);
    } on Object {
      opened = false;
    }
    if (!mounted) return;
    setState(() {
      _steamBusy = false;
      if (_selected != game) return;
      if (!opened) {
        _steamStatus = action == SteamAction.store
            ? '无法打开商店，请检查系统默认浏览器。'
            : '未能打开 Steam，请先安装并登录客户端。';
      } else if (action == SteamAction.install) {
        _steamStatus = '安装请求已交给 Steam。请在客户端确认，完成后可点「启动」。';
      } else if (action == SteamAction.run) {
        _steamStatus = '已请求 Steam 启动游戏或合集。';
      }
    });
  }

  Widget _officialGames() {
    final term = normalize(_officialSearch.text);
    final matches = widget.official
        .where(
          (g) =>
              g.rank(term) >= 0 || normalize(g.source!.original).contains(term),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _officialSearch,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: '搜索 MAME 免费街机',
            suffixIcon: _officialSearch.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    onPressed: () => setState(_officialSearch.clear),
                    icon: const Icon(Icons.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (matches.isNotEmpty) {
              Navigator.pop(context, matches.first.digest);
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            '${matches.length} 款来自 MAME 官网。首次请在原站勾选非商业用途并下载，校验通过后自动开玩。已下载的可离线玩。',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? const Center(child: Text('没有匹配的免费街机'))
              : ListView.separated(
                  key: PageStorageKey(('mame', term)),
                  itemCount: matches.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Colors.white10),
                  itemBuilder: (_, i) {
                    final game = matches[i];
                    final ready = widget.downloads.installed(game);
                    return ListTile(
                      key: ValueKey('site-${game.source!.key}'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        game.title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        game.source!.original,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                        ),
                      ),
                      trailing: Text(
                        ready ? '开玩  ›' : '原站下载  ›',
                        style: TextStyle(
                          color: ready
                              ? const Color(0xff7fe7bb)
                              : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, game.digest),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _steamEdition(ArcadeTitle game) {
    final enabled = !_busy && !_steamBusy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(game.edition, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        if (game.free)
          const Text('免费本体已收录这款游戏。', style: TextStyle(color: Color(0xff7fe7bb)))
        else if (game.needsDlc)
          const Text(
            '本作是合集的付费内容，安装免费本体后仍需拥有对应游戏。',
            style: TextStyle(color: Colors.amber),
          ),
        Text(
          game.steamOnDevice
              ? (game.free
                    ? '由 Steam 确认安装并运行，进入合集后选择游戏。'
                    : '需在 Steam 拥有对应版本。安装和运行由 Steam 客户端完成。')
              : (game.canImport
                    ? '此 Steam 版仅支持 Windows。本机可以导入匹配的街机 ZIP。'
                    : '此 Steam 版仅支持 Windows。'),
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            if (game.steamOnDevice) ...[
              FilledButton.icon(
                onPressed: enabled
                    ? () => _steam(game, SteamAction.install)
                    : null,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  game.free
                      ? 'Steam 免费安装'
                      : game.needsDlc
                      ? '安装合集本体'
                      : '已拥有，Steam 安装',
                ),
              ),
              OutlinedButton.icon(
                onPressed: enabled ? () => _steam(game, SteamAction.run) : null,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('启动'),
              ),
            ],
            TextButton.icon(
              onPressed: enabled ? () => _steam(game, SteamAction.store) : null,
              icon: const Icon(Icons.open_in_new, size: 17),
              label: Text(
                game.free
                    ? '查看免费发行版'
                    : game.needsDlc
                    ? '查看单款 DLC'
                    : '查看 Steam 发行版',
              ),
            ),
          ],
        ),
        if (_steamStatus != null)
          Text(
            _steamStatus!,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
      ],
    );
  }

  Widget _catalogue() {
    final list = widget.games
        .where(
          (game) =>
              (_maker == _makers.first || game.maker == _maker) &&
              _available(game) &&
              game.matches(_search.text),
        )
        .toList();
    final countSteam = list.where((g) => g.steamOnDevice).length;
    final countLocal = list.where((g) => g.canImport).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (list.isNotEmpty) _select(list.first);
          },
          decoration: InputDecoration(
            hintText: '搜索游戏、厂商或 ZIP 名',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.clear),
                  ),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _filter(_maker, _makers, (s) => _maker = s)),
            const SizedBox(width: 8),
            Expanded(child: _filter(_source, _sources, (s) => _source = s)),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '${list.length} 款资料 · $countLocal 款支持导入 · 本机 Steam $countSteam 款',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _batch,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('批量导入'),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.amber)),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _maker = _makers.first;
                      _source = _sources.first;
                    }),
                    child: const Text('暂无匹配，清空搜索和筛选'),
                  ),
                )
              : ListView.separated(
                  key: PageStorageKey((_maker, _source, _search.text)),
                  itemCount: list.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Colors.white10),
                  itemBuilder: (_, i) {
                    final g = list[i];
                    final installed = g.sets.keys.any(_copies.containsKey);
                    return ListTile(
                      key: ValueKey(g.id),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        g.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          g.maker,
                          g.year,
                          g.genre,
                          if (g.canImport) '${g.id}.zip',
                        ].join(' · '),
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Text(
                        installed
                            ? '已导入  ›'
                            : !g.canImport
                            ? '仅发行版  ›'
                            : g.free
                            ? g.steamOnDevice
                                  ? 'Steam 免费  ›'
                                  : 'Windows 免费  ›'
                            : g.steam != null
                            ? g.steamOnDevice
                                  ? 'ZIP / Steam  ›'
                                  : 'ZIP / Win  ›'
                            : '导入  ›',
                        style: TextStyle(
                          color: installed || g.free
                              ? const Color(0xff7fe7bb)
                              : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      onTap: _busy ? null : () => _select(g),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _detail(ArcadeTitle game) {
    final extras = game
        .packages(_id)
        .where((key) => key != _id)
        .map((key) => '$key.zip')
        .join('、');
    final digest = _copies[_id];
    return ListView(
      key: ValueKey(game.id),
      children: [
        Text(
          game.title,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
        ),
        Text(
          '${game.maker} · ${game.year} · ${game.genre}\n${game.original}',
          style: const TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 20),
        if (game.steamOnDevice) ...[
          _steamEdition(game),
          const Divider(height: 30),
        ],
        if (!game.canImport)
          const Text('仅提供独立发行版，当前街机内核不支持本作的 ZIP 导入。')
        else ...[
          Text(
            '本地街机  ·  ${game.coreLabel(_id)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (_id == 'kovshxas') const Text('也可选择旧名 kovassg.zip，导入时仅调整副本名称。'),
          if (game.fbneo.containsKey(_id) && game.mame.containsKey(_id))
            const Text(
              '导入时按文件校验结果自动选择内核。',
              style: TextStyle(color: Colors.white70),
            ),
          if (game.sets.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final key in game.sets.keys)
                  ChoiceChip(
                    label: Text('$key.zip'),
                    selected: _id == key,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            _id = key;
                            _error = null;
                          }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          SelectableText(
            extras.isEmpty
                ? '选择 $_id.zip，保留压缩包原名。'
                : '选择 $_id.zip，保留压缩包原名。分包版本需同时选择 $extras，完整独立包可单独导入。',
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              '默认按空格投币，按回车开始。',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          if (game.graphicsNote)
            const Text(
              '此游戏部分版本可能存在画面或颜色异常。',
              style: TextStyle(color: Colors.amber),
            ),
          if (game.soundNote)
            const Text(
              '此版本在当前内核中可能有音效缺失。',
              style: TextStyle(color: Colors.amber),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (digest == null)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _import(game),
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(_busy ? '正在校验…' : '导入开玩'),
                )
              else ...[
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => Navigator.pop(context, digest),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('开始游戏'),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _remove(digest),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('移除导入副本'),
                ),
              ],
            ],
          ),
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SelectableText(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (game.steam != null && !game.steamOnDevice) ...[
          const Divider(height: 34),
          _steamEdition(game),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 670,
          height: 630,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    if (_selected != null || _showOfficial)
                      IconButton(
                        tooltip: '返回列表',
                        onPressed: _busy
                            ? null
                            : () {
                                if (_showOfficial) {
                                  setState(() => _showOfficial = false);
                                } else {
                                  _select(null);
                                }
                              },
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    Expanded(
                      child: Text(
                        _showOfficial ? '原站免费街机' : '经典街机',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_selected == null &&
                        !_showOfficial &&
                        widget.official.isNotEmpty)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _showOfficial = true),
                        child: Text('原站下载 · ${widget.official.length}'),
                      ),
                    IconButton(
                      tooltip: '关闭经典街机',
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _showOfficial
                      ? _officialGames()
                      : _selected == null
                      ? _catalogue()
                      : _detail(_selected!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
