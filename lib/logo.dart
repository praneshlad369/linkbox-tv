import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'store.dart';

/// Channel logos are kept on the TV, so they show at once the next time.
/// They are in Android's cache folder, which the TV empties by itself when space is short.
class Logos {
  static Directory? dir; // not set: logos are not kept
  static const _atOnce = 6, _maxBytes = 8 << 20;
  static final _broken = <String>{};
  static final _waiting = <Completer<void>>[];
  static int _busy = 0;
  static final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'Mozilla/5.0';

  /// Refresh tries the logos that did not work again.
  static void retry() => _broken.clear();

  static Future<Uint8List> load(String url) async {
    final file = dir == null ? null : File('${dir!.path}/${fileKey(url)}');
    if (file != null) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      } on FileSystemException {
        // not kept yet
      }
    }
    if (_broken.contains(url)) throw 'No logo';
    // The logo asked for last goes first: it is the one on the screen now.
    if (_busy >= _atOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _busy++;
    }
    try {
      final bytes = await _download(url).timeout(const Duration(seconds: 20));
      if (file != null) _keep(file, bytes).ignore();
      return bytes;
    } catch (_) {
      _broken.add(url);
      rethrow;
    } finally {
      _waiting.isEmpty ? _busy-- : _waiting.removeLast().complete();
    }
  }

  static Future<Uint8List> _download(String url) async {
    final res = await (await _http.getUrl(Uri.parse(url))).close();
    if (res.statusCode != 200) {
      res.drain<void>().ignore();
      throw 'No logo';
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in res) {
      bytes.add(part);
      if (bytes.length > _maxBytes) throw 'Logo is too big';
    }
    if (bytes.isEmpty) throw 'No logo';
    return bytes.takeBytes();
  }

  static Future<void> _keep(File file, Uint8List bytes) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes);
    await tmp.rename(file.path);
  }
}

@immutable
class LogoImage extends ImageProvider<LogoImage> {
  final String url;
  const LogoImage(this.url);

  @override
  Future<LogoImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(LogoImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1);

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    try {
      return await decode(await ui.ImmutableBuffer.fromUint8List(await Logos.load(url)));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this)); // so it can be tried again
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is LogoImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
