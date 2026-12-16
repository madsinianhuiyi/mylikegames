import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';

void main() {
  test('FCEUmm decodes the offline demo, sound and two controller inputs', () {
    final file = File('fc/assets/Rainfall (Europe).nes');
    final data = file.readAsBytesSync();
    using((arena) {
      final buffer = arena<Uint8>(data.length);
      buffer.asTypedList(data.length).setAll(0, data);
      expect(arcadeLoad('Rainfall (Europe).nes'.toNativeUtf8(allocator: arena), buffer, data.length), isTrue);
    });
    addTearDown(arcadeClose);
    for (int frame = 0; frame < 161; frame++) {
      arcadeStep(0, 0);
    }
    expect(arcadeWidth(), 256);
    expect(arcadeHeight(), 240);
    expect(arcadeRate(), inInclusiveRange(49, 61));
    expect(arcadeSamples(), greaterThan(0));
    expect(arcadeRam()[0x29], 1);
    for (int frame = 0; frame < 5; frame++) {
      arcadeStep(frame < 3 ? 8 : 0, 0);
    }
    expect(arcadeRam()[0x29], 0);
    final previous = arcadeRam()[0x203];
    for (int frame = 0; frame < 24; frame++) {
      arcadeStep(128, 64);
    }
    expect(arcadeRam()[0x203], isNot(previous));
  });
}
