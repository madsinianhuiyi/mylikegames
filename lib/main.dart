import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

import 'arcade.dart';
import 'arcade_panel.dart';
import 'console.dart';
import 'desktop.dart';
import 'downloads.dart';
import 'lan.dart';
import 'library.dart';
import 'machine.dart';
import 'online_panel.dart';
import 'panels.dart';
import 'ps1_titles.dart';
import 'storage.dart';

void main() => runApp(const StarArcade());

const gold = Color(0xffffc560);
const panel = Color(0xff1c2030);

class StarArcade extends StatelessWidget {
  const StarArcade({super.key, this.storage, this.silent = false});
  final Directory? storage;
  final bool silent;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '星火游戏厅',
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: gold,
        brightness: Brightness.dark,
      ).copyWith(primary: gold, onPrimary: const Color(0xff241a0b)),
      fontFamily: Platform.isMacOS
          ? 'PingFang SC'
          : Platform.isWindows
          ? 'Microsoft YaHei UI'
          : null,
      dialogTheme: const DialogThemeData(
        backgroundColor: Color(0xff1a2339),
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: const PopupMenuThemeData(color: panel),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xff27334c),
        contentTextStyle: TextStyle(color: Colors.white),
      ),
      scaffoldBackgroundColor: const Color(0xff10131e),
      fontFamilyFallback: const ['PingFang SC', 'Microsoft YaHei UI'],
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 42),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: Shelf(storage: storage, silent: silent),
  );
}

class Shelf extends StatefulWidget {
  const Shelf({super.key, required this.storage, required this.silent});
  final Directory? storage;
  final bool silent;
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  final _catalog = Library.load();
  final _search = TextEditingController();
  late final root = widget.storage ?? saveDirectory();
  late final downloads = GameDownloads(root);
  Set<String>? _installed;
  late final p = Preferences(root);
  final scroll = ScrollController();
  late final PadPoller pads;
  final _searchFocus = FocusNode();
  bool _busy = false, _drag = false;
  GameSystem? selectedSystem;
  String section = '首页', filter = '全部';
  Snapshot? last;
  static const menu = {
    '首页': Icons.home_rounded,
    '在线游戏': Icons.cloud_download_outlined,
    '经典街机': Icons.sports_esports_rounded,
    '已下载': Icons.offline_pin_outlined,
    '最近玩过': Icons.history_rounded,
    '我的收藏': Icons.favorite_rounded,
    '全部游戏': Icons.grid_view_rounded,
    '双人游戏': Icons.people_alt_rounded,
    '金手指': Icons.bolt_rounded,
    '本地卡带': Icons.folder_rounded,
  };
  @override
  void initState() {
    super.initState();
    pads = PadPoller(context, _pad, silent: widget.silent);
    _refresh();
  }

  void _refresh() {
    last = null;
    for (final id in p.recent) {
      try {
        final file = Snapshot.slot(root, id, 'auto');
        if (file.existsSync()) {
          last = Snapshot.read(file, id);
          break;
        }
      } on Object {
        continue;
      }
    }
  }

  void _pad(int one, int two, int down) {
    if (down == 0 || _busy) return;
    if (down & 1 != 0) {
      _section('首页');
      return;
    }
    Desktop.navigate(down);
  }

  @override
  void dispose() {
    pads.dispose();
    _search.dispose();
    _searchFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  void _effect() {
    if (p.effects && !p.muted && !widget.silent) {
      Desktop.cue();
    }
  }

  void _persist() {
    try {
      p.save();
    } on FileSystemException {
      _message('偏好设置写入失败，请检查磁盘权限。');
    }
  }

  void _top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _section(String name, {String category = '全部'}) {
    _effect();
    _top();
    _searchFocus.unfocus();
    setState(() {
      section = name;
      selectedSystem = null;
      filter = category;
      _search.clear();
    });
  }

  void _query(String text) {
    _top();
    setState(() {
      _search.text = text;
      _search.selection = TextSelection.collapsed(offset: text.length);
    });
  }

  Future<void> _start(
    Library library,
    Future<Cartridge?> Function() read, {
    bool resume = false,
    Game? lan,
  }) async {
    if (_busy) return;
    _effect();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _drag = false;
    });
    final machine = Machine(root);
    LanGame? session;
    try {
      final game = await read();
      if (!mounted || game == null) return;
      if (lan != null) {
        session = await showDialog<LanGame>(
          context: context,
          builder: (_) => LanPanel(game.digest, game.title),
        );
        if (!mounted || session == null) return;
      }
      final auto = Snapshot.slot(root, game.digest, 'auto');
      if (lan == null && auto.existsSync() && !resume) {
        final choice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: Text(game.title),
            content: Text(
              '上次游玩  ${auto.lastModifiedSync().toString().substring(0, 16)}\n继续上次进度，或从标题画面开始。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('从头开始'),
              ),
              FilledButton(
                autofocus: true,
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('继续游戏'),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        resume = choice;
      }
      machine.load(game, network: session != null);
      machine.configure(p);
      if (resume) {
        machine.loadSlot('auto');
        machine.undo = null;
      }
      final selected = p.profiles[game.digest];
      if (selected != null && session == null) {
        machine.selectProfile(
          library.profiles.where((e) => e.title == selected).firstOrNull,
        );
      }
      p.remember(p.recent, game.digest, 100);
      p.remember(p.searches, _search.text.trim(), 8);
      _persist();
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Console(
            machine: machine,
            profiles: library.profiles,
            silent: widget.silent,
            prefs: p,
            lan: session,
          ),
        ),
      );
    } on FormatException catch (e) {
      if (mounted) _message(e.message);
    } on Object {
      if (mounted) _message('无法载入卡带，请检查文件和存档目录。');
    } finally {
      session?.close();
      if (machine.game != null) machine.close(persist: false);
      if (mounted) {
        setState(() {
          _busy = false;
          _installed = null;
          _refresh();
        });
      }
    }
  }

  Future<Cartridge?> _readOnline(Library lib, Game g) async {
    String? error;
    if (downloads.installed(g)) {
      try {
        return await downloads.load(g, lib);
      } on Object {
        error = '缓存读取或校验失败，请重新下载或导入。光盘请先在「已下载」中移除旧缓存。';
      }
    }
    if (!mounted) return null;
    return showDialog<Cartridge>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OnlinePanel(
        game: g,
        library: lib,
        store: downloads,
        cachedError: error,
      ),
    );
  }

  Future<void> _classics([String query = '']) async {
    final library = await _catalog;
    if (!mounted || _busy) return;
    _searchFocus.unfocus();
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ClassicBrowser(
        games: library.classics,
        official: library.online
            .where((g) => g.system == GameSystem.arcade)
            .toList(),
        downloads: downloads,
        root: root,
        prefs: p,
        query: query,
      ),
    );
    if (!mounted) return;
    setState(_refresh);
    if (id == null) return;
    final online = library.online
        .where((g) => g.digest == id && g.system == GameSystem.arcade)
        .firstOrNull;
    if (online != null) {
      await _start(library, () => _readOnline(library, online));
      return;
    }
    final source = p.local[id];
    if (source != null) {
      await _start(library, () => _local(library, source, expected: id));
    }
  }

  Future<void> _removeDownload(Game game) async {
    if (_busy ||
        !await confirm(
          context,
          '移除《${game.title}》？',
          '只移除游戏厅缓存的文件，保留原文件、存档和收藏。',
          '移除',
        )) {
      return;
    }
    if (!mounted) return;
    try {
      await downloads.remove(game);
      if (mounted) {
        setState(() {
          _installed = null;
          if (section == '已下载') {
            filter = '全部';
            selectedSystem = null;
          }
        });
      }
    } on FileSystemException {
      if (mounted) _message('缓存移除失败，请确认文件未被占用。');
    }
  }

  Future<Cartridge> _local(Library lib, String path, {String? expected}) async {
    final value = await lib.local(path);
    if (expected != null && expected != value.digest) {
      throw const FormatException('文件内容已变化，请重新打开这张卡带');
    }
    p.local[value.digest] = path;
    p.systems[value.digest] = value.system.name;
    return value;
  }

  Future<Cartridge?> _choose(Library library) async {
    const types = XTypeGroup(
      label: 'FC · SFC · GB · GBA · MD · 街机 · PS1',
      extensions: Library.extensions,
    );
    final file = await openFile(acceptedTypeGroups: [types]);
    return file == null ? null : _local(library, file.path);
  }

  Future<Cartridge> _drop(Library library, DropDoneDetails details) async {
    if (details.files.length != 1) throw const FormatException('请一次拖入一张卡带');
    final file = details.files.single;
    final bookmark = file.extraAppleBookmark;
    final access =
        bookmark != null &&
        await DesktopDrop.instance.startAccessingSecurityScopedResource(
          bookmark: bookmark,
        );
    try {
      return await _local(library, file.path);
    } finally {
      if (access) {
        await DesktopDrop.instance.stopAccessingSecurityScopedResource(
          bookmark: bookmark,
        );
      }
    }
  }

  Widget _nav(bool compact) {
    final items = [
      for (final e in menu.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: ListTile(
            dense: true,
            selected: e.key == section,
            selectedColor: gold,
            selectedTileColor: gold.withValues(alpha: .12),
            iconColor: Colors.white54,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: Icon(e.value, size: 21),
            title: Text(
              e.key,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            onTap: () {
              if (compact) Navigator.pop(context);
              if (e.key == '经典街机') {
                _classics();
                return;
              }
              _section(e.key);
            },
          ),
        ),
    ];
    return Material(
      color: const Color(0xff111728),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      'native/stararcade.png',
                      height: 40,
                      width: 40,
                      cacheWidth: 96,
                    ),
                  ),
                  const SizedBox(width: 9),
                  const Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '星火游戏厅',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'STAR ARCADE',
                            style: TextStyle(
                              color: gold,
                              fontSize: 10,
                              letterSpacing: 2.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: items),
            ),
            const Divider(color: Colors.white10),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('游戏设置'),
              onTap: () {
                if (compact) Navigator.pop(context);
                showDialog<void>(
                  context: context,
                  builder: (_) => SettingsPanel(p),
                );
              },
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Game _extra(String id, String title, [ArcadeTitle? classic]) {
    final ps1 = p.systems[id] == GameSystem.ps1.name
        ? identifyPs1(title)
        : null;
    return Game(
      {
        'title': classic?.title ?? ps1?.title ?? title,
        'system': p.systems[id],
        'file': '',
        'digest': id,
        'cover': '',
        'preview': '',
        'requested': false,
      },
      {
        'genre': classic?.genre ?? (id == demoHash ? '试玩' : '本地'),
        if (ps1 != null) 'names': ps1.names,
        if (classic != null)
          'names': [
            title,
            classic.original,
            ...classic.aliases,
            ...classic.makerNames,
          ],
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 900;
    return Scaffold(
      drawer: narrow ? Drawer(child: _nav(true)) : null,
      body: SafeArea(
        child: FutureBuilder<Library>(
          future: _catalog,
          builder: (ctx, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('游戏目录无法读取，请检查安装文件。'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final lib = snapshot.requireData;
            final installed = _installed ??= lib.online
                .where(downloads.installed)
                .map((g) => g.digest)
                .toSet();
            final catalogue = [...lib.games, ...lib.online];
            final all = {for (final g in catalogue) g.digest: g};
            all[demoHash] = _extra(demoHash, 'Rainfall · 雨滴');
            for (final entry in p.local.entries) {
              if (all.containsKey(entry.key)) continue;
              final filename = path.basename(entry.value);
              final classic = p.systems[entry.key] == GameSystem.arcade.name
                  ? lib.classicFiles[filename.toLowerCase()]
                  : null;
              final game = _extra(entry.key, filename, classic);
              all[entry.key] = game;
              if (classic != null || game.system == GameSystem.ps1) {
                catalogue.add(game);
              }
            }
            final term = _search.text.trim();
            final classicMatches =
                (selectedSystem == null ||
                        selectedSystem == GameSystem.arcade) &&
                    const {'首页', '全部游戏', '在线游戏', '本地卡带'}.contains(section) &&
                    (term.isNotEmpty || selectedSystem == GameSystem.arcade)
                ? lib.classics.where((g) => g.matches(term)).length
                : 0;
            final home =
                selectedSystem == null &&
                section == '首页' &&
                term.isEmpty &&
                filter == '全部';
            final recent = p.recent
                .map((id) => all[id])
                .whereType<Game>()
                .toList();
            final hero =
                all[last?.digest] ??
                lib.games.firstWhere(
                  (g) => g.title == '魂斗罗',
                  orElse: () => lib.games.first,
                );
            final sectionGames = switch (section) {
              '在线游戏' => lib.online,
              '已下载' =>
                lib.online.where((g) => installed.contains(g.digest)).toList(),
              '最近玩过' => recent,
              '我的收藏' =>
                p.favorites.map((id) => all[id]).whereType<Game>().toList(),
              '本地卡带' =>
                p.local.keys.map((id) => all[id]).whereType<Game>().toList(),
              '双人游戏' => catalogue.where((g) => g.coop).toList(),
              '金手指' =>
                lib.games
                    .where((g) => g.exact || g.suggestion != null)
                    .toList(),
              _ => catalogue,
            };
            final counts = <GameSystem, int>{};
            for (final g in sectionGames) {
              counts[g.system] = (counts[g.system] ?? 0) + 1;
            }
            final base = selectedSystem == null
                ? (home ? lib.games : sectionGames)
                : sectionGames
                      .where((g) => g.system == selectedSystem)
                      .toList();
            final genres = base.map((game) => game.genre).toSet();
            final remote = base.where(
              (g) => g.source != null && !installed.contains(g.digest),
            );
            final direct = remote.where((g) => g.source!.url != null).length;
            final manual = remote.length - direct;
            const order = [
              '动作',
              '射击',
              '格斗',
              '体育',
              '角色',
              '益智',
              '冒险',
              '赛车',
              '策略',
              '音乐',
              '棋牌',
              '其他',
              '本地',
              '试玩',
            ];
            final games = Library(base, lib.profiles)
                .search(term, filter == '星标精选')
                .where(
                  (g) =>
                      filter == '全部' ||
                      filter == '星标精选' ||
                      (filter == '可直下' &&
                          g.source?.url != null &&
                          !installed.contains(g.digest)) ||
                      (filter == '原站下载' &&
                          g.source != null &&
                          g.source!.url == null &&
                          !installed.contains(g.digest)) ||
                      (filter == '可离线' &&
                          (g.source == null || installed.contains(g.digest))) ||
                      filter == g.genre ||
                      (filter == '双人' && g.coop),
                )
                .toList();
            Future<Cartridge?> read(Game g) async {
              if (g.digest == demoHash) return lib.bundled();
              if (g.source != null) return _readOnline(lib, g);
              if (g.file.isNotEmpty) return lib.bundled(g);
              try {
                return await _local(
                  lib,
                  p.local[g.digest]!,
                  expected: g.digest,
                );
              } on FileSystemException {
                throw const FormatException('本地文件已移动或访问权限失效，请重新打开卡带。');
              }
            }

            void play(Game g, {bool resume = false, bool link = false}) =>
                _start(
                  lib,
                  () => read(g),
                  resume: resume,
                  lan: link ? g : null,
                );
            void open() => _start(lib, () => _choose(lib));
            void demo() => _start(lib, lib.bundled);
            Widget card(Game g) => GameCard(
              key: ValueKey(g.digest),
              game: g,
              ready: installed.contains(g.digest),
              remove: installed.contains(g.digest)
                  ? () => _removeDownload(g)
                  : null,
              play: () => play(g),
              link: () => play(g, link: true),
              favorite: p.favorites.contains(g.digest),
              duration: p.times.containsKey(g.digest)
                  ? p.duration(g.digest)
                  : null,
              toggle: () {
                _effect();
                setState(() {
                  if (!p.favorites.remove(g.digest)) p.favorites.add(g.digest);
                  _persist();
                });
              },
            );
            return DropTarget(
              enable: !_busy,
              onDragEntered: (_) => setState(() => _drag = true),
              onDragExited: (_) => setState(() => _drag = false),
              onDragDone: (d) => _start(lib, () => _drop(lib, d)),
              child: Stack(
                children: [
                  Row(
                    children: [
                      if (!narrow) SizedBox(width: 200, child: _nav(false)),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final small = box.maxWidth < 650;
                            final margin = small ? 12.0 : 26.0;
                            final width = box.maxWidth - margin * 2;
                            final cols = ((width + 14) / (small ? 160 : 185))
                                .floor()
                                .clamp(1, 10);
                            final itemWidth = (width - 14 * (cols - 1)) / cols;
                            final itemHeight = (itemWidth * .74 + 76).clamp(
                              166.0,
                              260.0,
                            );
                            Widget heading(String title, String page) =>
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 16,
                                    bottom: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => _section(
                                          page,
                                          category: title == '精选游戏'
                                              ? '星标精选'
                                              : '全部',
                                        ),
                                        child: const Text('查看全部  ›'),
                                      ),
                                    ],
                                  ),
                                );
                            Widget strip(List<Game> list) => SizedBox(
                              height: itemHeight,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: min(10, list.length),
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 14),
                                itemBuilder: (_, i) => SizedBox(
                                  width: itemWidth,
                                  child: card(list[i]),
                                ),
                              ),
                            );
                            final picks = lib.games
                                .where((g) => g.featured)
                                .toList();
                            return Padding(
                              padding: EdgeInsets.symmetric(horizontal: margin),
                              child: Column(
                                children: [
                                  SizedBox(
                                    height: small ? 64 : 78,
                                    child: Row(
                                      children: [
                                        if (narrow)
                                          IconButton(
                                            tooltip: '游戏菜单',
                                            onPressed: () =>
                                                Scaffold.of(ctx).openDrawer(),
                                            icon: const Icon(Icons.menu),
                                          ),
                                        Expanded(
                                          child: TextField(
                                            controller: _search,
                                            focusNode: _searchFocus,
                                            onChanged: (_) {
                                              _top();
                                              setState(() {});
                                            },
                                            onSubmitted: (_) {
                                              if (games.isNotEmpty) {
                                                play(games.first);
                                              } else if (classicMatches > 0) {
                                                _classics(term);
                                              }
                                            },
                                            decoration: InputDecoration(
                                              isDense: true,
                                              hintText: small
                                                  ? '搜索游戏'
                                                  : '搜索游戏名、拼音、首字母或英文',
                                              hintStyle: const TextStyle(
                                                color: Colors.white54,
                                                fontSize: 14,
                                              ),
                                              filled: true,
                                              fillColor: panel,
                                              prefixIcon: const Icon(
                                                Icons.search_rounded,
                                              ),
                                              suffixIcon: term.isNotEmpty
                                                  ? IconButton(
                                                      tooltip: '清空',
                                                      onPressed: () =>
                                                          _query(''),
                                                      icon: const Icon(
                                                        Icons.close,
                                                      ),
                                                    )
                                                  : p.searches.isEmpty
                                                  ? null
                                                  : PopupMenuButton<String>(
                                                      tooltip: '搜索历史',
                                                      icon: const Icon(
                                                        Icons.history,
                                                      ),
                                                      onSelected: (s) {
                                                        if (s.isEmpty) {
                                                          setState(
                                                            p.searches.clear,
                                                          );
                                                          _persist();
                                                        } else {
                                                          _query(s);
                                                        }
                                                      },
                                                      itemBuilder: (_) => [
                                                        for (final s
                                                            in p.searches)
                                                          PopupMenuItem(
                                                            value: s,
                                                            child: Text(s),
                                                          ),
                                                        const PopupMenuItem(
                                                          value: '',
                                                          child: Text('清除历史'),
                                                        ),
                                                      ],
                                                    ),
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(13),
                                                borderSide: BorderSide.none,
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (!small) const SizedBox(width: 18),
                                        if (small)
                                          IconButton(
                                            tooltip: '内置试玩',
                                            onPressed: demo,
                                            icon: const Icon(
                                              Icons.sports_esports,
                                            ),
                                          )
                                        else
                                          TextButton.icon(
                                            onPressed: demo,
                                            icon: const Icon(
                                              Icons.sports_esports_outlined,
                                            ),
                                            label: const Text('内置试玩'),
                                          ),
                                        if (!small) const SizedBox(width: 10),
                                        if (small)
                                          IconButton.filled(
                                            tooltip: '打开卡带',
                                            onPressed: open,
                                            icon: const Icon(Icons.folder_open),
                                          )
                                        else
                                          FilledButton.icon(
                                            onPressed: open,
                                            icon: const Icon(Icons.folder_open),
                                            label: const Text('打开卡带'),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (counts.length > 1 ||
                                      selectedSystem != null)
                                    SizedBox(
                                      height: 50,
                                      child: ListView(
                                        scrollDirection: Axis.horizontal,
                                        children: [
                                          for (final system in <GameSystem?>[
                                            null,
                                            ...GameSystem.values.where(
                                              counts.containsKey,
                                            ),
                                          ])
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 8,
                                              ),
                                              child: Center(
                                                child: ChoiceChip(
                                                  key: ValueKey(
                                                    'system-${system?.name ?? "all"}',
                                                  ),
                                                  showCheckmark: false,
                                                  selected:
                                                      selectedSystem == system,
                                                  label: Text(
                                                    system == null
                                                        ? '全部平台'
                                                        : '${system.label}  ${counts[system]}',
                                                  ),
                                                  selectedColor: gold,
                                                  labelStyle: TextStyle(
                                                    color:
                                                        selectedSystem == system
                                                        ? Colors.black
                                                        : Colors.white70,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                  onSelected: (_) {
                                                    _top();
                                                    setState(() {
                                                      selectedSystem = system;
                                                      filter = '全部';
                                                    });
                                                  },
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  Expanded(
                                    child: CustomScrollView(
                                      controller: scroll,
                                      slivers: [
                                        SliverToBoxAdapter(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (home) ...[
                                                _HeroBanner(
                                                  game: hero,
                                                  snapshot: last,
                                                  play: () => play(
                                                    hero,
                                                    resume: last != null,
                                                  ),
                                                  duration: p.duration(
                                                    hero.digest,
                                                  ),
                                                ),
                                                const SizedBox(height: 16),
                                              ],
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      term.isNotEmpty
                                                          ? '搜索结果'
                                                          : home
                                                          ? '游戏大厅'
                                                          : selectedSystem !=
                                                                    null &&
                                                                section == '首页'
                                                          ? '${selectedSystem!.label} 游戏'
                                                          : section,
                                                      style: const TextStyle(
                                                        fontSize: 20,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  if (home &&
                                                      width >= 470 &&
                                                      lib.online.isNotEmpty)
                                                    TextButton(
                                                      onPressed: () =>
                                                          _section('在线游戏'),
                                                      child: Text(
                                                        '在线 ${lib.online.length} 款',
                                                      ),
                                                    ),
                                                  if (home)
                                                    const Text(
                                                      '内置 ',
                                                      style: TextStyle(
                                                        color: Colors.white60,
                                                      ),
                                                    ),
                                                  Text(
                                                    '${games.length} 款',
                                                    style: const TextStyle(
                                                      color: Colors.white60,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  TextButton.icon(
                                                    onPressed: games.isEmpty
                                                        ? null
                                                        : () => play(
                                                            games[Random()
                                                                .nextInt(
                                                                  games.length,
                                                                )],
                                                          ),
                                                    icon: const Icon(
                                                      Icons.shuffle_rounded,
                                                      size: 17,
                                                    ),
                                                    label: const Text('随机玩'),
                                                  ),
                                                ],
                                              ),
                                              SizedBox(
                                                height: 56,
                                                child: ListView(
                                                  scrollDirection:
                                                      Axis.horizontal,
                                                  children: [
                                                    for (final name in [
                                                      '全部',
                                                      if (direct > 0 ||
                                                          filter == '可直下')
                                                        '可直下',
                                                      if (manual > 0 ||
                                                          filter == '原站下载')
                                                        '原站下载',
                                                      if (filter == '可离线' ||
                                                          (remote.isNotEmpty &&
                                                              remote.length <
                                                                  base.length))
                                                        '可离线',
                                                      if (base.any(
                                                        (g) => g.featured,
                                                      ))
                                                        '星标精选',
                                                      if (base.any(
                                                        (g) => g.coop,
                                                      ))
                                                        '双人',
                                                      ...order.where(
                                                        genres.contains,
                                                      ),
                                                    ])
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              right: 8,
                                                            ),
                                                        child: Center(
                                                          child: ChoiceChip(
                                                            showCheckmark:
                                                                false,
                                                            label: Text(name),
                                                            labelStyle: TextStyle(
                                                              color:
                                                                  filter == name
                                                                  ? Colors.black
                                                                  : Colors
                                                                        .white70,
                                                            ),
                                                            selectedColor: gold,
                                                            backgroundColor:
                                                                panel,
                                                            side:
                                                                BorderSide.none,
                                                            selected:
                                                                filter == name,
                                                            onSelected: (_) {
                                                              setState(
                                                                () => filter =
                                                                    filter ==
                                                                        name
                                                                    ? '全部'
                                                                    : name,
                                                              );
                                                              _top();
                                                            },
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              if (home &&
                                                  recent.isNotEmpty) ...[
                                                heading('最近玩过', '最近玩过'),
                                                strip(recent),
                                              ],
                                              if (home) ...[
                                                heading('精选游戏', '全部游戏'),
                                                strip(picks),
                                                heading('双人同乐', '双人游戏'),
                                                strip(
                                                  lib.games
                                                      .where((g) => g.coop)
                                                      .toList(),
                                                ),
                                                const Padding(
                                                  padding: EdgeInsets.only(
                                                    top: 24,
                                                    bottom: 14,
                                                  ),
                                                  child: Text(
                                                    '全部游戏',
                                                    style: TextStyle(
                                                      fontSize: 19,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (section == '在线游戏' &&
                                                  term.isEmpty &&
                                                  filter == '全部')
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 14,
                                                      ),
                                                  child: Text(
                                                    [
                                                      if (direct > 0)
                                                        '$direct 款点击下载后自动启动',
                                                      if (manual > 0)
                                                        '$manual 款在原站确认下载后自动载入',
                                                      '已下载的游戏可离线玩',
                                                    ].join(' · '),
                                                    style: const TextStyle(
                                                      color: Colors.white70,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                              if (classicMatches > 0)
                                                Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: TextButton.icon(
                                                    onPressed: () =>
                                                        _classics(term),
                                                    icon: const Icon(
                                                      Icons
                                                          .sports_esports_rounded,
                                                    ),
                                                    label: Text(
                                                      term.isEmpty
                                                          ? '经典街机 · 卡普空、SNK、科乐美等 $classicMatches 款资料 ›'
                                                          : '经典街机匹配 $classicMatches 款 · 查看版本与来源 ›',
                                                    ),
                                                  ),
                                                ),
                                              if (section == '金手指')
                                                const Padding(
                                                  padding: EdgeInsets.only(
                                                    bottom: 14,
                                                  ),
                                                  child: Text(
                                                    '试用方案可能与汉化版本不同，启用前会自动备份进度。',
                                                  ),
                                                ),
                                              if (section == '本地卡带')
                                                const Padding(
                                                  padding: EdgeInsets.only(
                                                    bottom: 14,
                                                  ),
                                                  child: Text(
                                                    '拖入 NES、SFC、SMC、GB、GBA、MD、GEN 或单卡 ZIP。街机可在「经典街机」批量导入 MAME 或 FBNeo 原名 ZIP，PS1 支持 CUE + BIN、CHD、PBP、ISO 和 PS-X EXE。',
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (games.isEmpty)
                                          SliverToBoxAdapter(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                top: 35,
                                              ),
                                              child: Center(
                                                child: Text(
                                                  classicMatches > 0
                                                      ? '点击上方「经典街机」查看发行版或导入已有游戏。'
                                                      : term.isNotEmpty
                                                      ? '没有找到游戏，试试其他名称或分类。'
                                                      : section == '我的收藏'
                                                      ? '点击游戏封面上的爱心即可收藏。'
                                                      : section == '已下载'
                                                      ? '在「在线游戏」里下载或导入后，就能在这里离线玩。'
                                                      : '这里还没有游戏。',
                                                ),
                                              ),
                                            ),
                                          )
                                        else
                                          SliverPadding(
                                            padding: const EdgeInsets.only(
                                              bottom: 28,
                                            ),
                                            sliver: SliverGrid.builder(
                                              gridDelegate:
                                                  SliverGridDelegateWithFixedCrossAxisCount(
                                                    crossAxisCount: cols,
                                                    mainAxisSpacing: 16,
                                                    crossAxisSpacing: 14,
                                                    mainAxisExtent: itemHeight,
                                                  ),
                                              itemCount: games.length,
                                              itemBuilder: (_, i) =>
                                                  card(games[i]),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_drag)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0xed17192b),
                        child: Center(
                          child: Text(
                            '松开以载入卡带',
                            style: TextStyle(fontSize: 22, color: gold),
                          ),
                        ),
                      ),
                    ),
                  if (_busy)
                    const Positioned.fill(
                      child: AbsorbPointer(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.game,
    required this.snapshot,
    required this.play,
    required this.duration,
  });
  final Game game;
  final Snapshot? snapshot;
  final VoidCallback play;
  final String duration;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final small = box.maxWidth < 530;
      return Container(
        height: small ? 170 : 212,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          color: const Color(0xff223462),
          border: Border.all(color: Colors.white12),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: box.maxWidth * (small ? 0.78 : .56),
                height: double.infinity,
                child: snapshot == null
                    ? Image.asset(
                        assets + game.preview,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.none,
                      )
                    : Image.memory(
                        snapshot!.thumbnail,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.none,
                      ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: const [
                    Color(0xff253964),
                    Color(0xfd24375e),
                    Color(0x1024375e),
                  ],
                  stops: [0, small ? 0.29 : .44, small ? 1.0 : .85],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 18 : 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    snapshot == null
                        ? '经典推荐    ·    双人游戏'
                        : '上次游玩    ·    $duration',
                    style: const TextStyle(
                      color: gold,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: box.maxWidth * .65,
                    child: Text(
                      game.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: small ? 25 : 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: play,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(snapshot == null ? '立即开玩' : '继续游戏'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class GameCard extends StatefulWidget {
  const GameCard({
    super.key,
    this.ready = false,
    this.remove,
    required this.game,
    required this.play,
    required this.toggle,
    required this.favorite,
    required this.duration,
    required this.link,
  });
  final Game game;
  final VoidCallback play, toggle, link;
  final bool favorite;
  final bool ready;
  final VoidCallback? remove;
  final String? duration;
  @override
  State<GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<GameCard> {
  bool hover = false, focused = false, preview = false;
  Timer? timer;
  void update() {
    timer?.cancel();
    setState(() => preview = hover || focused);
    if (preview && widget.game.source == null) {
      timer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => setState(() => preview = !preview),
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final lit = hover || focused;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        boxShadow: lit
            ? [BoxShadow(color: gold.withValues(alpha: .19), blurRadius: 15)]
            : null,
      ),
      child: Material(
        color: panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lit ? gold : Colors.white10, width: 1.3),
          borderRadius: BorderRadius.circular(15),
        ),
        child: InkWell(
          onTap: widget.play,
          onHover: (v) {
            hover = v;
            update();
          },
          onFocusChange: (v) {
            focused = v;
            update();
          },
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: Colors.black),
                        if (g.source != null)
                          OnlineCover(g, ready: widget.ready)
                        else if (g.file.isEmpty)
                          const Icon(
                            Icons.videogame_asset_outlined,
                            size: 46,
                            color: gold,
                          )
                        else
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: SizedBox.expand(
                              key: ValueKey(preview),
                              child: Image.asset(
                                assets + (preview ? g.preview : g.cover),
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.none,
                                cacheWidth: 320,
                              ),
                            ),
                          ),
                        if (lit)
                          Center(
                            child: CircleAvatar(
                              backgroundColor: gold,
                              child: Icon(
                                g.source == null || widget.ready
                                    ? Icons.play_arrow_rounded
                                    : g.source!.url == null
                                    ? Icons.open_in_new_rounded
                                    : Icons.cloud_download_rounded,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        if (g.featured)
                          const Positioned(
                            top: 6,
                            left: 6,
                            child: CircleAvatar(
                              radius: 12,
                              backgroundColor: Colors.black87,
                              child: Icon(
                                Icons.star_rounded,
                                color: gold,
                                size: 18,
                              ),
                            ),
                          ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: widget.favorite
                                  ? gold
                                  : Colors.white,
                            ),
                            tooltip: widget.favorite ? '取消收藏' : '收藏',
                            onPressed: widget.toggle,
                            icon: Icon(
                              widget.favorite
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: g.title,
                        child: Text(
                          g.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    if (g.suggestion != null || g.exact)
                      Tooltip(
                        message: g.exact ? '精确匹配' : '金手指可试用',
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: gold,
                          size: 17,
                        ),
                      ),
                  ],
                ),
                SizedBox(
                  height: 29,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            g.system.label,
                            if (g.version.isEmpty) g.genre else g.version,
                            if (g.coop) '双人',
                            ?widget.duration,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (widget.remove != null)
                        IconButton(
                          tooltip: '移除下载',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 28,
                          ),
                          onPressed: widget.remove,
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 17,
                            color: Colors.white70,
                          ),
                        ),
                      if (g.coop && g.system == GameSystem.fc)
                        IconButton(
                          tooltip: '局域网双人',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 28,
                          ),
                          onPressed: widget.link,
                          icon: const Icon(
                            Icons.lan_outlined,
                            size: 17,
                            color: gold,
                          ),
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
