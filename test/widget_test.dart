import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arcade/bindings.dart';
import 'package:star_arcade/console.dart';
import 'package:star_arcade/main.dart';

void main(){
  testWidgets('Browse, search, play, pause and return using offline assets', (tester)async{
    final storage = Directory.systemTemp.createTempSync('star-widget-');
    addTearDown(() => storage.deleteSync(recursive:true));
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(1160,720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(StarArcade(storage: storage,silent:true));
    await tester.pumpAndSettle();
    expect(find.text('685 款'),findsOneWidget);
    await tester.tap(find.text('星标精选'));
    await tester.pumpAndSettle();
    expect(find.text('16 款'),findsOneWidget);
    await tester.enterText(find.byType(TextField),'热血篮球');
    await tester.pumpAndSettle();
    expect(find.byType(GameCard),findsWidgets);
    await tester.tap(find.text('内置试玩'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds:400));
    await tester.pump();
    expect(find.byType(Console),findsOneWidget);
    final console=tester.widget<Console>(find.byType(Console));
    expect(console.machine.game!.demo,isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for(int frame=0;frame<6;frame++){await tester.pump(const Duration(milliseconds:21));}
    expect(arcadeRam()[0x29],0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    final frozen=console.machine.frames;
    await tester.pump(const Duration(milliseconds:120));
    expect(console.machine.frames,frozen);
    expect(console.machine.paused,isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.pumpAndSettle();
    await tester.tap(find.text('无限生命'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds:60));
    expect(arcadeRam()[0x25],8);
    tester.view.physicalSize=const Size(375,420);
    await tester.pump();
    await tester.tap(find.byTooltip('返回游戏库'));
    await tester.pumpAndSettle();
    expect(find.byType(Console),findsNothing);
    expect(storage.listSync().whereType<File>().length,1);
    expect(tester.takeException(),isNull);
  });
}
