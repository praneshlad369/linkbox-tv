import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linkbox_tv/screens/home.dart';
import 'package:linkbox_tv/screens/links.dart';
import 'package:linkbox_tv/store.dart';

/// Uses the home and Links pages with remote keys, without internet. SHOTS=folder also saves pictures.
void main() {
  final shots = Platform.environment['SHOTS'];

  testWidgets('home and links with the remote', (t) async {
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    late Store store;
    late Directory dir;
    await t.runAsync(() async {
      await (FontLoader('Outfit')..addFont(rootBundle.load('assets/fonts/Outfit.ttf'))).load();
      await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      dir = await Directory.systemTemp.createTemp('home');
      store = Store(dir);
      await store.load();
      final list = StringBuffer('#EXTM3U\n');
      for (var i = 0; i < 63; i++) {
        list.write('#EXTINF:-1 group-title="${i < 40 ? 'News' : i < 60 ? 'Music' : 'Kids'}",Channel $i (${i.isEven ? 1080 : 576}p)\nhttp://x/$i.m3u8\n');
      }
      await store.cache(defaultLink, '$list');
    });
    addTearDown(() => dir.deleteSync(recursive: true));

    Future<void> settle([int turns = 6]) async {
      for (var i = 0; i < turns; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> shot(String name) async {
      if (shots != null) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$shots/$name.png'));
    }

    Future<void> key(LogicalKeyboardKey k, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await t.sendKeyEvent(k);
        await t.pump(const Duration(milliseconds: 200));
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    // The words inside whatever is selected.
    String on() {
      final e = FocusManager.instance.primaryFocus!.context! as Element;
      final words = <String>[];
      void visit(Element x) {
        final w = x.widget;
        if (w is Text) words.add(w.data ?? '');
        x.visitChildren(visit);
      }

      visit(e);
      return words.join('|').trim();
    }

    const up = LogicalKeyboardKey.arrowUp, down = LogicalKeyboardKey.arrowDown;
    const left = LogicalKeyboardKey.arrowLeft, right = LogicalKeyboardKey.arrowRight, ok = LogicalKeyboardKey.select;

    await t.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Outfit', scaffoldBackgroundColor: const Color(0xFF0E0B1A)), home: Home(store)));
    await settle(40); // reads the saved list from the disk
    expect(on(), 'Channel 0|Full HD');

    await key(left); // stays at the edge
    expect(on(), 'Channel 0|Full HD');
    await key(right, 6);
    expect(on(), 'Channel 4|Full HD');
    await shot('home');
    await key(down, 3);
    expect(on(), 'Channel 19|SD');
    await t.binding.handlePopRoute(); // Back: top of the list, on the open group
    await settle();
    expect(on(), 'All');
    await key(up);
    expect(['Search', 'Refresh', 'Links'], contains(on()));
    await key(down);
    expect(on(), 'All');
    await key(right, 2);
    expect(on(), 'News'); // biggest group first
    await key(right);
    await key(ok);
    expect(on(), 'Channel 40|Full HD');
    await key(up);
    expect(on(), 'Music');
    await key(down);

    Future<void> hold() async {
      await t.sendKeyDownEvent(ok);
      await t.sendKeyRepeatEvent(ok);
      await t.sendKeyRepeatEvent(ok);
      await t.sendKeyUpEvent(ok);
      await settle();
    }

    await hold();
    await key(right);
    await hold();
    expect(store.favourites, {'http://x/40.m3u8', 'http://x/41.m3u8'});
    await key(up);
    await key(left, 2); // News, Favourites
    expect(on(), 'Favourites');
    await key(ok);
    await key(right);
    expect(on(), 'Channel 41|SD');
    await shot('favourites');
    await hold(); // removing the last one keeps the remote on a channel
    expect(on(), 'Channel 40|Full HD');
    await hold();
    expect(store.favourites, isEmpty);
    expect(on(), 'Favourites');

    await t.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Outfit', scaffoldBackgroundColor: const Color(0xFF0E0B1A)),
        home: Links(store, store.all)));
    await settle();
    expect(on(), 'Add new link');
    await shot('links');
    await key(down, 2);
    await key(right);
    expect(on(), 'Remove');
    await key(ok);
    await shot('remove');
    expect(on(), 'Keep');
    await key(right);
    await key(ok);
    expect(store.links.length, 2);
    await settle();
  });
}
