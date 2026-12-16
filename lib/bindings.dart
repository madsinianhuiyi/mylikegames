import 'dart:ffi';

import 'package:ffi/ffi.dart';

@Native<Bool Function(Pointer<Utf8>, Pointer<Uint8>, Size)>(
  symbol: 'arcade_load',
)
external bool arcadeLoad(Pointer<Utf8> name, Pointer<Uint8> bytes, int length);

@Native<
  Bool Function(
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Uint8>,
    Size,
  )
>(symbol: 'arcade_open_system')
external bool arcadeOpenSystem(
  Pointer<Utf8> module,
  Pointer<Utf8> file,
  Pointer<Utf8> system,
  Pointer<Uint8> bytes,
  int length,
);

@Native<Void Function()>(symbol: 'arcade_close')
external void arcadeClose();

@Native<Void Function()>(symbol: 'arcade_reset')
external void arcadeReset();

@Native<Void Function(Uint16, Uint16)>(symbol: 'arcade_step')
external void arcadeStep(int first, int second);

@Native<Uint32 Function()>(symbol: 'arcade_width')
external int arcadeWidth();

@Native<Uint32 Function()>(symbol: 'arcade_height')
external int arcadeHeight();

@Native<Double Function()>(symbol: 'arcade_rate')
external double arcadeRate();

@Native<Size Function()>(symbol: 'arcade_samples')
external int arcadeSamples();

@Native<Size Function()>(symbol: 'arcade_save_size')
external int arcadeSaveSize();

@Native<Pointer<Uint8> Function()>(symbol: 'arcade_ram')
external Pointer<Uint8> arcadeRam();

@Native<Pointer<Uint8> Function()>(symbol: 'arcade_save')
external Pointer<Uint8> arcadeSave();

@Native<Pointer<Uint8> Function()>(symbol: 'arcade_pixels')
external Pointer<Uint8> arcadePixels();

@Native<Void Function()>(symbol: 'arcade_clear')
external void arcadeClear();

@Native<Void Function(Pointer<Utf8>)>(symbol: 'arcade_enable')
external void arcadeEnable(Pointer<Utf8> code);

@Native<Bool Function()>(symbol: 'sound_start')
external bool soundStart();

@Native<Void Function()>(symbol: 'sound_stop')
external void soundStop();

@Native<Size Function()>(symbol: 'arcade_state_size')
external int arcadeStateSize();
@Native<Bool Function(Pointer<Uint8>, Size)>(symbol: 'arcade_snapshot')
external bool arcadeSnapshot(Pointer<Uint8> bytes, int size);
@Native<Bool Function(Pointer<Uint8>, Size)>(symbol: 'arcade_restore')
external bool arcadeRestore(Pointer<Uint8> bytes, int size);
