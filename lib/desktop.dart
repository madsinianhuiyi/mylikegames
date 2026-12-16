import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Desktop {
  static const channel = MethodChannel('stararcade/desktop');
  // Original two-note square-wave cue, 8-bit mono PCM.
  static final _cue = Uint8List.fromList([
    ...'RIFF'.codeUnits,
    164,
    2,
    0,
    0,
    ...'WAVEfmt '.codeUnits,
    16,
    0,
    0,
    0,
    1,
    0,
    1,
    0,
    64,
    31,
    0,
    0,
    64,
    31,
    0,
    0,
    1,
    0,
    8,
    0,
    ...'data'.codeUnits,
    128,
    2,
    0,
    0,
    for (int n = 0; n < 640; n++)
      128 + (n ~/ (n < 240 ? 7 : 5) % 2 == 0 ? 1 : -1) * ((640 - n) ~/ 28),
  ]);
  static Future<void> cue() async {
    try {
      await channel.invokeMethod<void>('cue', _cue);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<bool> fullscreen(bool enabled) async {
    try {
      return await channel.invokeMethod<bool>('fullscreen', enabled) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static void navigate(int pressed) {
    final node = FocusManager.instance.primaryFocus;
    if (node == null) return;
    for (final entry in {
      16: TraversalDirection.up,
      32: TraversalDirection.down,
      64: TraversalDirection.left,
      128: TraversalDirection.right,
    }.entries) {
      if (pressed & entry.key != 0) node.focusInDirection(entry.value);
    }
    final context = node.context;
    if (context == null || !context.mounted) return;
    if (pressed & 264 != 0) {
      Actions.maybeInvoke(context, const ActivateIntent());
    }
    if (pressed & 1 != 0) Navigator.maybeOf(context)?.maybePop();
  }
}

class PadPoller {
  PadPoller(
    this.context,
    this.onInput, {
    required bool silent,
    bool play = false,
  }) {
    if (!silent) {
      _stack.add(this);
      _timer = Timer.periodic(Duration(milliseconds: play ? 16 : 40), _poll);
    }
  }
  static final _stack = <PadPoller>[];
  final BuildContext context;
  final void Function(int one, int two, int pressed) onInput;
  Timer? _timer;
  int _last = 0;
  bool _waiting = false;
  Future<void> _poll(Timer timer) async {
    if (_waiting ||
        _stack.lastOrNull != this ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        !context.mounted ||
        ModalRoute.of(context)?.isActive != true) {
      return;
    }
    _waiting = true;
    try {
      final bits = await Desktop.channel.invokeMethod<int>('pads') ?? 0;
      if (!context.mounted || !timer.isActive || _stack.lastOrNull != this) {
        return;
      }
      final one = bits & 65535, two = bits >> 16, down = (one | two) & ~_last;
      _last = one | two;
      if (ModalRoute.of(context)?.isCurrent == true) {
        onInput(one, two, down);
      } else if (Navigator.of(context).userGestureInProgress == false &&
          down != 0) {
        Desktop.navigate(down);
      }
    } on MissingPluginException {
      timer.cancel();
    } on PlatformException {
      _last = 0;
    } finally {
      _waiting = false;
    }
  }

  void dispose() {
    _timer?.cancel();
    _stack.remove(this);
  }
}
