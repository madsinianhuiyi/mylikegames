import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/lan.dart';

void main() {
  test(
    'LAN peers agree on both ports and pause, then detect disconnect',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final host = server.first.then(
        (s) => LanGame.pair(s, true, 'digest', '123456'),
      );
      final join = Socket.connect(
        server.address,
        server.port,
      ).then((s) => LanGame.pair(s, false, 'digest', '123456'));
      final pair = await Future.wait([host, join]);
      final a = pair.first, b = pair.last;
      addTearDown(a.close);
      addTearDown(b.close);
      final first = <(int, int)>[], second = <(int, int)>[];
      int x = 0, y = 64;
      for (
        int i = 0;
        i < 80 && (first.length < 30 || second.length < 30);
        i++
      ) {
        final one = a.next(() => ++x), two = b.next(() => ++y);
        if (one != null) first.add(one);
        if (two != null) second.add(two);
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      expect(first.length, greaterThanOrEqualTo(30));
      expect(second.take(30), first.take(30));
      expect(first.first, (1, 65));
      final pause = Completer<void>();
      final closed = Completer<void>();
      a.addListener(() {
        if (a.remotePaused && !pause.isCompleted) pause.complete();
        if (a.disconnected && !closed.isCompleted) closed.complete();
      });
      b.pause(true);
      await pause.future.timeout(const Duration(seconds: 2));
      expect(a.next(() => 1), isNull);
      b.close();
      await closed.future.timeout(const Duration(seconds: 2));
      expect(a.disconnected, true);
    },
  );
  test('Wrong room or cartridge closes both ends before gameplay', () async {
    for (final data in [('other', '123456'), ('same', '654321')]) {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final host = server.first.then(
        (s) => LanGame.pair(s, true, 'same', '123456'),
      );
      final join = Socket.connect(
        server.address,
        server.port,
      ).then((s) => LanGame.pair(s, false, data.$1, data.$2));
      await Future.wait([
        expectLater(host, throwsFormatException),
        expectLater(join, throwsFormatException),
      ]);
    }
  });
}
