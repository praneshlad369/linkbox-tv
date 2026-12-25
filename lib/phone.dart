import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'store.dart';

/// A small page on the home Wi-Fi for pasting a link from a phone.
/// It runs only while the Add link screen is open, and its address has a random code.
class PhonePage {
  final HttpServer _server;
  final String address;
  PhonePage._(this._server, this.address);

  static Future<PhonePage?> start(void Function(String url, String name) onLink) async {
    final ip = await _wifiAddress();
    if (ip == null) return null;
    final r = Random.secure();
    final code = List.generate(6, (_) => 'abcdefghjkmnpqrstuvwxyz23456789'[r.nextInt(31)]).join();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    server.listen((req) async {
      try {
        await _answer(req, code, onLink);
      } catch (_) {
        req.response.close().ignore();
      }
    });
    return PhonePage._(server, 'http://$ip:${server.port}/$code');
  }

  void stop() => _server.close(force: true);

  static Future<void> _answer(HttpRequest req, String code, void Function(String, String) onLink) async {
    final res = req.response;
    if (req.uri.path != '/$code') {
      res.statusCode = 404;
      return res.close();
    }
    res.headers.contentType = ContentType.html;
    if (req.method != 'POST') {
      res.write(_page(''));
      return res.close();
    }
    final body = <int>[];
    await for (final part in req) {
      body.addAll(part);
      if (body.length > 16384) {
        res.statusCode = 413;
        return res.close();
      }
    }
    final form = Uri.splitQueryString(utf8.decode(body, allowMalformed: true));
    final url = cleanLink(form['url'] ?? '');
    if (url == null) {
      res.write(_page('That does not look like a link. Please check it and try again.'));
      return res.close();
    }
    res.write(_page('Sent. Look at your TV.'));
    await res.close();
    final name = (form['name'] ?? '').trim();
    onLink(url, name.length > 40 ? name.substring(0, 40) : name);
  }

  static Future<String?> _wifiAddress() async {
    final all = [
      for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in n.addresses) a.address
    ];
    return all.where((a) => a.startsWith('192.168.')).firstOrNull ?? all.firstOrNull;
  }

  static String _page(String message) => '''<!DOCTYPE html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>LinkBox TV</title>
<style>body{font:17px system-ui;background:#0e0b1a;color:#fff;margin:0;padding:28px 20px;max-width:520px}
h1{font-size:24px;margin:0 0 6px}label{display:block;margin:20px 0 6px;color:#bbb}
input{width:100%;box-sizing:border-box;font-size:17px;padding:14px;border-radius:10px;border:1px solid #4a3f78;background:#1d1733;color:#fff}
button{margin-top:24px;width:100%;font-size:18px;font-weight:600;padding:15px;border:0;border-radius:10px;background:#c4b5fd;color:#1a1330}
p{color:#c4b5fd;min-height:1.3em}</style>
<h1>Add a link to your TV</h1><p role="status">$message</p>
<form method="post"><label for="u">Link (m3u, m3u8 or video)</label>
<input id="u" name="url" type="text" inputmode="url" autocapitalize="off" autocorrect="off" required placeholder="https://">
<label for="n">Name (you can leave this empty)</label><input id="n" name="name" maxlength="40">
<button>Send to TV</button></form></html>''';
}
