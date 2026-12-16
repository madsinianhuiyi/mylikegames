import 'dart:ffi';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';
import 'package:star_arcade/library.dart';
import 'package:star_arcade/machine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late Machine machine;
  late Library library;
  setUpAll(()async{library=await Library.load();});
  setUp((){
    directory=Directory.systemTemp.createTempSync('star-machine-');
    machine=Machine(directory);
  });
  tearDown((){
    machine.close();
    directory.deleteSync(recursive:true);
  });

  test('Simultaneous players and single-frame taps',(){
    final pad=machine.controller;
    pad.press(PhysicalKeyboardKey.keyJ);
    pad.press(PhysicalKeyboardKey.period);
    pad.press(PhysicalKeyboardKey.arrowUp);
    pad.held.remove(PhysicalKeyboardKey.period);
    expect(pad.sample(),(1,272));
    expect(pad.sample(),(1,16));
    pad.clear();
    expect(pad.sample(),(0,0));
  });

  test('Save survives cartridge changes and incorrect save sizes are never overwritten',()async{
    final demo=await library.bundled();
    machine.load(demo);
    final file=machine.saveFile;
    expect(arcadeSaveSize(),greaterThan(0));
    arcadeSave()[27]=49;
    machine.toggle('0025:08',true);
    machine.load(await library.bundled(library.games.first));
    expect(machine.codes,isEmpty);
    expect(file.readAsBytesSync()[27],49);
    machine.load(demo);
    expect(arcadeSave()[27],49);
    machine.close();
    file.writeAsBytesSync([1,2,3]);
    expect(()=>machine.load(demo),throwsFormatException);
    machine.close();
    expect(file.readAsBytesSync(),[1,2,3]);
  });

  test('Native single-ROM ZIP import, unicode names and invalid files',()async{
    final demo=await library.bundled();
    final raw=File.fromUri(directory.uri.resolve('本地卡带.nes'))..writeAsBytesSync(demo.bytes);
    expect((await library.local(raw.path)).digest,demoHash);
    final zip=File.fromUri(directory.uri.resolve('游戏.zip'));
    final archive=Archive()..addFile(ArchiveFile.bytes('folder/游戏.nes',demo.bytes));
    zip.writeAsBytesSync(ZipEncoder().encode(archive));
    final unzipped=await library.local(zip.path);
    expect(unzipped.digest,demoHash);
    expect(unzipped.name,'游戏.nes');
    machine.load(unzipped);
    expect(arcadeWidth(),256);
    archive.addFile(ArchiveFile.bytes('second.nes',demo.bytes));
    zip.writeAsBytesSync(ZipEncoder().encode(archive));
    await expectLater(library.local(zip.path),throwsFormatException);
    expect(()=>library.decode('bad.nes',Uint8List(16)),throwsFormatException);
    expect(()=>library.decode('short.nes',demo.bytes.sublist(0,28)),throwsFormatException);
    expect(()=>library.decode('bad.nes',demo.bytes,expected:'broken'),throwsFormatException);
  });

  test('Suggested cheat profile and reset remain tied to one game',()async{
    final game=library.games.firstWhere((item)=>item.suggestion!=null);
    machine.load(await library.bundled(game));
    final profile=library.profiles.firstWhere((item)=>item.title==game.suggestion);
    machine.selectProfile(profile);
    machine.toggle(profile.cheats.keys.first,true);
    machine.reset();
    expect(machine.codes,hasLength(1));
    machine.selectProfile(null);
    expect(machine.codes,isEmpty);
  });
}
