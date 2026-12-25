import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 24 << 20; // TVs have little memory
  final dir = await const MethodChannel('m3uplayer').invokeMethod<String>('filesDir');
  final store = Store(Directory(dir!));
  await store.load();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'LinkBox TV',
    theme: ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'Outfit',
      scaffoldBackgroundColor: const Color(0xFF0B0B0D),
      colorScheme: const ColorScheme.dark(primary: Color(0xFF14B8A6)),
    ),
    home: Home(store),
  ));
}
