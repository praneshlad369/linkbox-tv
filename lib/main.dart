import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'logo.dart';
import 'screens/home.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 24 << 20; // TVs have little memory
  final dir = await const MethodChannel('m3uplayer').invokeMethod<String>('filesDir');
  final store = Store(Directory(dir!));
  Logos.dir = Directory('${store.dir.parent.path}/cache/logos');
  await store.load();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'LinkBox TV',
    theme: ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'Outfit',
      scaffoldBackgroundColor: night,
      colorScheme: const ColorScheme.dark(primary: lilac, surface: panel),
    ),
    home: Home(store),
  ));
}
