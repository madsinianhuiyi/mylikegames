import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

bool _local(InternetAddress ip) {
  final b = ip.rawAddress;
  return b.length == 4 &&
      (ip.isLoopback ||
          b[0] == 10 ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31));
}

// Each peer runs its own copy of the same cartridge. The ordered TCP stream
// carries a versioned greeting followed by one fixed-width input per frame.
class LanGame extends ChangeNotifier {
  LanGame._(this.socket, this.host);
  final Socket socket;
  final bool host;
  final _own = Queue<int>(), _remote = Queue<int>();
  bool disconnected = false, remotePaused = false;
  bool _closed = false;
  Timer? _heartbeat;
  final _seen = Stopwatch()..start();
  static Future<LanGame> pair(
    Socket socket,
    bool host,
    String digest,
    String pin,
  ) async {
    final game = LanGame._(socket, host);
    final connected = Completer<void>();
    final greeting = ascii.encode('STAR1/$digest/$pin\n');
    int index = 0, high = -1;
    void fail() {
      if (!connected.isCompleted) {
        connected.completeError(const FormatException('请核对房间码和卡带版本'));
      }
      game._lost();
    }

    socket.setOption(SocketOption.tcpNoDelay, true);
    socket.listen(
      (chunk) {
        game._seen.reset();
        for (final byte in chunk) {
          if (game._closed) return;
          if (index < greeting.length) {
            if (greeting[index++] != byte) {
              fail();
              return;
            }
            if (index == greeting.length) {
              if (host) socket.add(greeting);
              connected.complete();
            }
          } else if (high < 0) {
            high = byte;
          } else {
            final word = high * 256 + byte;
            high = -1;
            if (word == 514) continue;
            if (word == 512 || word == 513) {
              game.remotePaused = word == 513;
              game.notifyListeners();
            } else if (word > 511 || game._remote.length >= 16) {
              fail();
              return;
            } else {
              game._remote.add(word);
            }
          }
        }
      },
      onDone: fail,
      onError: (Object e) => fail(),
    );
    socket.done.catchError((Object error) {
      fail();
    });
    if (!host) socket.add(greeting);
    try {
      await connected.future.timeout(const Duration(seconds: 8));
    } on Object {
      game.close();
      rethrow;
    }
    game._heartbeat = Timer.periodic(const Duration(seconds: 2), (_) {
      if (game._seen.elapsed.inSeconds >= 10) {
        game._lost();
      } else {
        game._send(514);
      }
    });
    return game;
  }

  void _lost() {
    if (_closed || disconnected) return;
    disconnected = true;
    _heartbeat?.cancel();
    socket.destroy();
    notifyListeners();
  }

  void _send(int word) {
    if (!_closed && !disconnected) socket.add([word >> 8, word & 255]);
  }

  void pause(bool paused) => _send(paused ? 513 : 512);
  (int, int)? next(int Function() sample) {
    if (disconnected || _closed || remotePaused) return null;
    if (_own.length < 3) {
      final input = sample() & 511;
      _own.add(input);
      _send(input);
    }
    if (_remote.isEmpty) return null;
    final a = _own.removeFirst(), b = _remote.removeFirst();
    return host ? (a, b) : (b, a);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _heartbeat?.cancel();
    socket.destroy();
    dispose();
  }
}

class LanPanel extends StatefulWidget {
  const LanPanel(this.digest, this.title, {super.key});
  final String digest, title;
  @override
  State<LanPanel> createState() => _LanPanelState();
}

class _LanPanelState extends State<LanPanel> {
  final invite = TextEditingController();
  ServerSocket? server;
  Socket? pending;
  String? error, room;
  bool busy = false, done = false;
  @override
  void dispose() {
    server?.close();
    if (!done) pending?.destroy();
    invite.dispose();
    super.dispose();
  }

  Future<void> connect(bool host) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      String pin;
      if (host) {
        final adapters = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        );
        final ip = adapters
            .expand((i) => i.addresses)
            .where(_local)
            .firstOrNull;
        if (ip == null) throw const FormatException('未找到局域网，请先连接到同一网络');
        server = await ServerSocket.bind(ip, 0);
        if (!mounted) {
          await server!.close();
          return;
        }
        pin = (100000 + Random.secure().nextInt(900000)).toString();
        setState(() => room = '${ip.address}:${server!.port}/$pin');
        pending = await server!.first.timeout(const Duration(minutes: 3));
        if (!_local(pending!.remoteAddress)) {
          throw const FormatException('仅允许局域网连接');
        }
      } else {
        final parts = invite.text.trim().split(RegExp('[:/]'));
        final ip = InternetAddress.tryParse(parts.first);
        final port = parts.length == 3 ? int.tryParse(parts[1]) : null;
        if (ip == null ||
            !_local(ip) ||
            port == null ||
            port <= 0 ||
            port > 65535 ||
            !RegExp(r'^\d{6}$').hasMatch(parts.last)) {
          throw const FormatException('请填写房主显示的完整地址和房间码');
        }
        pin = parts.last;
        pending = await Socket.connect(
          ip,
          port,
          timeout: const Duration(seconds: 6),
        );
      }
      if (!mounted) {
        pending?.destroy();
        return;
      }
      final session = await LanGame.pair(pending!, host, widget.digest, pin);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
        session.close();
        return;
      }
      done = true;
      Navigator.pop(context, session);
    } on Object catch (e) {
      pending?.destroy();
      if (mounted) {
        setState(() {
          busy = false;
          room = null;
          error = e is FormatException ? e.message : '连接失败或超时，请检查局域网权限和地址。';
        });
      }
    } finally {
      await server?.close();
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('局域网双人 · 测试版'),
    content: SizedBox(
      width: 380,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.title}\n双方选择相同版本，使用各自的 1P 按键。联机从头开始，单机存档保持不变。'),
          const SizedBox(height: 16),
          if (room != null) ...[
            const Text('把下面整行发给同一局域网的朋友'),
            SelectableText(room!, style: const TextStyle(fontSize: 19)),
          ] else
            TextField(
              controller: invite,
              enabled: !busy,
              decoration: const InputDecoration(hintText: '粘贴房主的地址和房间码'),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      if (!busy) ...[
        TextButton(onPressed: () => connect(true), child: const Text('创建房间')),
        FilledButton(
          onPressed: () => connect(false),
          child: const Text('加入房间'),
        ),
      ],
    ],
  );
}
